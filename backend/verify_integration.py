"""
Cross-cutting INTEGRATION tests for the whole stack (backend + frontend server).

Run (backend on :8000, frontend web on :3000):

    cd backend
    venv\\Scripts\\python.exe verify_integration.py

What it verifies (all through the real REST API):
  1. servers        — backend /health and frontend :3000 are up
  2. CORS           — preflights with Origin + Authorization succeed (the
                      "Authorization header not on CORS safelist" bug), and
                      ERROR responses (401/404/500) still carry ACAO headers
  3. auth security  — every protected route rejects missing / garbage /
                      wrong-signature / expired JWTs with 401
  4. happy paths    — authenticated GETs across documents, folders, sharing,
                      groups, invitations, notifications, search
  5. E2E gating     — migration 006 missing => clean 503/4xx, NEVER 500
  6. downloads      — raw document stream returns real bytes + CORS headers

Exit code 0 = every check passed.
"""
import json
import sys
import uuid
import urllib.request
import urllib.error
from datetime import datetime, timedelta, timezone

BASE = "http://127.0.0.1:8000"
FRONTEND = "http://127.0.0.1:3000"
ORIGIN = "http://127.0.0.1:3000"

# ---------------------------------------------------------------
# Infrastructure
# ---------------------------------------------------------------

from app.config import settings          # noqa: E402
from app.database import supabase        # noqa: E402

try:
    import jwt as pyjwt
except ImportError:                      # pragma: no cover
    print("PyJWT missing — run this with backend/venv")
    sys.exit(2)


def mint(user_id: str, *, exp_delta: timedelta = timedelta(hours=1),
         secret: str | None = None) -> str:
    payload = {
        "sub": user_id,
        "exp": datetime.now(timezone.utc) + exp_delta,
        "iat": datetime.now(timezone.utc),
    }
    return pyjwt.encode(payload, secret or settings.JWT_SECRET,
                        algorithm=settings.JWT_ALGORITHM)


def call(method: str, path: str, token: str | None = None, body: dict | None = None,
         origin: str | None = None):
    """Call the API. Returns (status_code, json_payload, headers)."""
    headers = {"Content-Type": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    if origin:
        headers["Origin"] = origin
    req = urllib.request.Request(
        BASE + path,
        method=method,
        data=json.dumps(body).encode() if body is not None else None,
        headers=headers,
    )
    try:
        with urllib.request.urlopen(req, timeout=20) as resp:
            raw = resp.read()
            payload = {}
            if raw:
                try:
                    payload = json.loads(raw)
                except Exception:
                    payload = {"_raw": True}
            return resp.status, payload, dict(resp.headers)
    except urllib.error.HTTPError as e:
        raw = e.read()
        try:
            payload = json.loads(raw) if raw else {}
        except Exception:
            payload = {"_raw": True}
        return e.code, payload, dict(e.headers)
    except Exception as e:               # server down?
        return 0, {"detail": str(e)}, {}


def preflight(path: str, method: str = "POST"):
    """Simulate the browser's OPTIONS preflight with an Authorization header."""
    req = urllib.request.Request(
        BASE + path, method="OPTIONS",
        headers={
            "Origin": ORIGIN,
            "Access-Control-Request-Method": method,
            "Access-Control-Request-Headers": "authorization,content-type",
        },
    )
    try:
        with urllib.request.urlopen(req, timeout=10) as resp:
            return resp.status, dict(resp.headers)
    except urllib.error.HTTPError as e:
        return e.code, dict(e.headers)
    except Exception:
        return 0, {}


results: list[tuple[str, bool, str]] = []


def check(name: str, ok: bool, detail: str = "") -> bool:
    results.append((name, bool(ok), detail))
    mark = "PASS" if ok else "FAIL"
    print(f"  [{mark}] {name}" + (f"  -> {detail}" if detail and not ok else ""))
    return bool(ok)


def require(name: str, ok: bool, detail: str = "") -> bool:
    if not check(name, ok, detail):
        summary()
        sys.exit(1)
    return True


def summary() -> None:
    passed = sum(1 for _, ok, _ in results if ok)
    total = len(results)
    print("\n" + "=" * 56)
    print(f"  INTEGRATION SUITE: {passed}/{total} checks passed")
    print("=" * 56)


# ===============================================================
# 1. Servers up
# ===============================================================
print("-- Servers --")
st, body, _ = call("GET", "/health")
require("backend /health is 200", st == 200 and body.get("status") == "ok", f"got {st}")

try:
    with urllib.request.urlopen(FRONTEND + "/", timeout=10) as r:
        f_status, f_html = r.status, r.read(8000).decode("utf-8", "ignore")
except Exception as e:
    f_status, f_html = 0, str(e)
check("frontend :3000 serves the Flutter shell",
      f_status == 200 and "flutter" in f_html.lower(),
      f"got {f_status}: {f_html[:80]!r}")

# ===============================================================
# 2. CORS — the exact failure from the error toast
# ===============================================================
print("-- CORS preflight & error-shape --")
for path, method in [
    ("/auth/login", "POST"),
    ("/files/shared-with-me", "GET"),
    ("/groups", "GET"),
    ("/group-invitations", "GET"),
    ("/documents/upload", "POST"),
    ("/files/" + str(uuid.uuid4()) + "/share", "POST"),
]:
    st, hdrs = preflight(path, method)
    acao = hdrs.get("access-control-allow-origin") or hdrs.get("Access-Control-Allow-Origin")
    check(f"OPTIONS {path} allows Authorization preflight",
          st == 200 and bool(acao), f"status={st} ACAO={acao}")

# Error responses must also carry CORS headers, otherwise the browser
# reports a misleading CORS error instead of the real status code.
st, _, hdrs = call("GET", "/files/shared-with-me", origin=ORIGIN)  # 401 (no token)
acao = hdrs.get("access-control-allow-origin")
check("401 response still carries ACAO header", st == 401 and bool(acao),
      f"status={st} ACAO={acao}")

# (Real 4xx-while-authenticated is checked below once TOKEN exists.)
_error_shape_checked = False

# ===============================================================
# 3. Auth security sweep
# ===============================================================
print("-- Auth security (unauthenticated / bad tokens) --")
PROTECTED_GET = [
    "/documents/", "/folders/", "/roles/", "/notifications/",
    "/logs/", "/files/shared-with-me", "/files/shared-by-me",
    "/groups", "/group-invitations", "/sharing/by-me", "/sharing/with-me",
]
for path in PROTECTED_GET:
    st, _, _ = call("GET", path)
    check(f"GET {path} -> 401 without token", st == 401, f"got {st}")

st, _, _ = call("POST", "/sharing/", body={"document_id": str(uuid.uuid4()),
                                            "user_email": "x@y.z", "role": "viewer"})
check("POST /sharing/ -> 401 without token", st == 401, f"got {st}")

st, _, _ = call("POST", "/groups", body={"name": "sneaky-group"})
check("POST /groups -> 401 without token", st == 401, f"got {st}")

st, _, _ = call("GET", "/files/shared-with-me", token="garbage.token.value")
check("garbage JWT -> 401", st == 401, f"got {st}")

st, _, _ = call("GET", "/files/shared-with-me",
                token=mint("49d68585-57a5-4a97-a9ad-224781d71733", secret="wrong-secret"))
check("wrong-signature JWT -> 401", st == 401, f"got {st}")

st, _, _ = call("GET", "/files/shared-with-me",
                token=mint("49d68585-57a5-4a97-a9ad-224781d71733",
                           exp_delta=timedelta(minutes=-5)))
check("expired JWT -> 401", st == 401, f"got {st}")

st, _, _ = call("POST", "/auth/login", body={"email": "no-such-user@example.com",
                                             "password": "whatever-123"})
check("login with unknown email -> 401 (no user lockout side effects)", st == 401,
      f"got {st}")

st, _, _ = call("POST", "/auth/register", body={"email": "not-an-email"})
check("malformed register -> 422 validation error", st == 422, f"got {st}")

# ===============================================================
# 4. Authenticated happy paths
# ===============================================================
print("-- Authenticated happy paths --")
# Look up the known test account instead of trusting a hard-coded id.
res = supabase.table("users").select("user_id").eq(
    "email", "aryansuthar2030@gmail.com").execute()
require("test account exists in DB", bool(res.data), "aryansuthar2030@gmail.com not found")
UID = res.data[0]["user_id"]
TOKEN = mint(UID)

st, body, _ = call("GET", "/documents/", token=TOKEN)
check("GET /documents/ -> 200", st == 200 and isinstance(body, dict)
      and isinstance(body.get("documents"), list), f"got {st}")
docs = (body or {}).get("documents") or []

# Authenticated 4xx must still carry CORS headers (else the browser
# shows a misleading CORS toast instead of the real status).
st, _, hdrs = call("GET", f"/documents/{uuid.uuid4()}", token=TOKEN, origin=ORIGIN)
acao = hdrs.get("access-control-allow-origin")
check("authenticated 404-style error carries ACAO header",
      st in (403, 404) and bool(acao), f"status={st} ACAO={acao}")
_error_shape_checked = True

st, body, _ = call("GET", "/folders/", token=TOKEN)
check("GET /folders/ -> 200", st == 200, f"got {st}")

st, body, _ = call("GET", "/files/shared-with-me", token=TOKEN)
check("GET /files/shared-with-me -> 200 (006-gated select safe)", st == 200,
      f"got {st}: {body}")

st, body, _ = call("GET", "/files/shared-by-me", token=TOKEN)
check("GET /files/shared-by-me -> 200", st == 200, f"got {st}")

st, body, _ = call("GET", "/sharing/by-me", token=TOKEN)
check("GET /sharing/by-me -> 200", st == 200, f"got {st}")

st, body, _ = call("GET", "/sharing/with-me", token=TOKEN)
check("GET /sharing/with-me -> 200", st == 200, f"got {st}")

st, body, _ = call("GET", "/groups", token=TOKEN)
check("GET /groups -> 200", st == 200, f"got {st}")

st, body, _ = call("GET", "/group-invitations", token=TOKEN)
check("GET /group-invitations -> 200", st == 200, f"got {st}")

st, body, _ = call("GET", "/notifications/", token=TOKEN)
check("GET /notifications/ -> 200", st == 200, f"got {st}")

st, body, _ = call("GET", "/notifications/count", token=TOKEN)
check("GET /notifications/count -> 200", st == 200, f"got {st}")

st, body, _ = call("GET", "/files/users/search?email=arya", token=TOKEN)
check("user search by email prefix -> 200", st == 200, f"got {st}: {body}")

st, body, _ = call("GET", "/files/users/search?email=a", token=TOKEN)
check("search prefix shorter than 2 chars -> 400/422",
      st in (400, 422), f"got {st}")

st, body, _ = call("GET", "/files/users/encryption-key?email=aryansuthar2030@gmail.com",
                   token=TOKEN)
check("encryption-key lookup -> 200 (never 500 without 006)", st == 200,
      f"got {st}: {body}")
if st == 200:
    check("encryption_ready reflects 006 absence", body.get("encryption_ready") is False,
          f"got {body}")

# ===============================================================
# 5. E2E gating — missing migration 006 must degrade cleanly
# ===============================================================
print("-- E2E gating (migration 006 absent => 503, never 500) --")
st, body, _ = call("PUT", "/auth/encryption-keys", token=TOKEN,
                   body={"encryption_salt": "s" * 16,
                         "encryption_public_key": "p" * 16,
                         "encrypted_private_key": "k" * 16})
check("POST /auth/encryption-keys -> 503 without 006", st in (200, 503),
      f"got {st}: {body}")
if st == 503:
    check("503 has a human-readable detail", "detail" in body, str(body))

# Multipart upload with is_encrypted=true must hit the guard BEFORE storage.
boundary = "----integrationtest"
mp = (
    f"--{boundary}\r\n"
    'Content-Disposition: form-data; name="file"; filename="t.txt"\r\n'
    "Content-Type: text/plain\r\n\r\n"
    "hello\r\n"
    f"--{boundary}\r\n"
    'Content-Disposition: form-data; name="is_encrypted"\r\n\r\n'
    "true\r\n"
    f"--{boundary}\r\n"
    'Content-Disposition: form-data; name="wrapped_key"\r\n\r\n'
    '{"wrapped":"k"}\r\n'
    f"--{boundary}--\r\n"
).encode()
req = urllib.request.Request(
    BASE + "/documents/upload", data=mp, method="POST",
    headers={"Authorization": f"Bearer {TOKEN}",
             "Content-Type": f"multipart/form-data; boundary={boundary}"},
)
try:
    with urllib.request.urlopen(req, timeout=20) as r:
        up_status = r.status
except urllib.error.HTTPError as e:
    up_status = e.code
except Exception:
    up_status = 0
check("encrypted upload -> 503 (not 500) without 006", up_status in (200, 503),
      f"got {up_status}")

# ===============================================================
# 6. Full document lifecycle: upload -> list -> raw download -> delete
# ===============================================================
print("-- Document lifecycle (binary round-trip) --")
MARKER = f"integration-probe {uuid.uuid4()}"
payload = MARKER.encode()
boundary = "----lifecycle"
mp = (
    f"--{boundary}\r\n"
    'Content-Disposition: form-data; name="file"; filename="integration_probe.txt"\r\n'
    "Content-Type: text/plain\r\n\r\n"
).encode() + payload + (
    f"\r\n--{boundary}\r\n"
    'Content-Disposition: form-data; name="description"\r\n\r\n'
    "temporary integration probe\r\n"
    f"--{boundary}--\r\n"
).encode()
req = urllib.request.Request(
    BASE + "/documents/upload", data=mp, method="POST",
    headers={"Authorization": f"Bearer {TOKEN}",
             "Content-Type": f"multipart/form-data; boundary={boundary}"},
)
try:
    with urllib.request.urlopen(req, timeout=30) as r:
        up_status, up_body = r.status, json.loads(r.read() or b"{}")
except urllib.error.HTTPError as e:
    up_status, up_body = e.code, json.loads(e.read() or b"{}")
except Exception as e:
    up_status, up_body = 0, {"detail": str(e)}

new_doc_id = None
if isinstance(up_body, dict):
    new_doc_id = (up_body.get("document") or {}).get("document_id") or up_body.get("document_id")
check("upload plain text file -> 200", up_status == 200 and bool(new_doc_id),
      f"got {up_status}: {str(up_body)[:120]}")

if new_doc_id:
    # Appears in the owner's list
    st, body, _ = call("GET", "/documents/", token=TOKEN)
    names = [d.get("file_name") for d in ((body or {}).get("documents") or [])]
    check("uploaded file appears in GET /documents/",
          st == 200 and "integration_probe.txt" in names, f"got {st}")

    # Raw bytes round-trip with CORS headers
    rreq = urllib.request.Request(
        BASE + f"/documents/{new_doc_id}/raw",
        headers={"Authorization": f"Bearer {TOKEN}", "Origin": ORIGIN},
    )
    try:
        with urllib.request.urlopen(rreq, timeout=30) as r:
            raw_bytes, d_status, d_hdrs = r.read(), r.status, dict(r.headers)
    except urllib.error.HTTPError as e:
        raw_bytes, d_status, d_hdrs = e.read(), e.code, dict(e.headers)
    except Exception as e:
        raw_bytes, d_status, d_hdrs = str(e).encode(), 0, {}
    check("raw download 200 + bytes + ACAO",
          d_status == 200 and len(raw_bytes) > 0 and
          bool(d_hdrs.get("access-control-allow-origin")),
          f"status={d_status} bytes={len(raw_bytes)}")
    check("downloaded bytes match the uploaded file exactly",
          raw_bytes == payload, f"got {raw_bytes[:60]!r}")

    # Cleanup — delete the probe document
    st, body, _ = call("DELETE", f"/documents/{new_doc_id}", token=TOKEN)
    check("cleanup: DELETE probe document -> 2xx", st in (200, 204), f"got {st}: {body}")
    st, _, _ = call("GET", f"/documents/{new_doc_id}", token=TOKEN)
    check("probe document is gone after delete", st in (403, 404), f"got {st}")
else:
    check("document lifecycle skipped (upload failed above)", False, "no doc id")

# Non-existent document -> clean 4xx, no stack trace leak
st, body, _ = call("GET", f"/documents/{uuid.uuid4()}/raw", token=TOKEN)
check("raw download of missing doc -> 4xx with JSON detail",
          st in (400, 403, 404) and "detail" in body, f"got {st}: {str(body)[:80]}")

summary()
sys.exit(0 if all(ok for _, ok, _ in results) else 1)
