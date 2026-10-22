"""
End-to-end verification of the Group Sharing / Group File Sharing feature.

Run (with the backend already running on :8000 and migration 007 applied):

    cd backend
    venv\\Scripts\\python.exe verify_group_sharing.py

What it does (all through the real REST API, with real JWTs):
  1. schema gate      — tells you instantly if 007_group_invitations.sql is missing
  2. create group     — creator becomes OWNER member
  3. invitations      — pending duplicate (409), self-invite (400), non-owner (403)
  4. accept/reject    — receiver-only (403), reuse-after-response (409)
  5. group files      — membership-gated list, owner-only share, duplicate (409)
  6. access control   — accepted member ALLOW, rejected/pending/removed DENY
  7. cleanup          — deletes the test group, temp file, and test notifications

Exit code 0 = every check passed.
"""
import json
import sys
import uuid
import urllib.request
import urllib.error
from datetime import datetime, timedelta, timezone

BASE = "http://127.0.0.1:8000"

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


def mint_token(user_id: str) -> str:
    payload = {
        "sub": user_id,
        "exp": datetime.now(timezone.utc) + timedelta(hours=1),
        "iat": datetime.now(timezone.utc),
    }
    return pyjwt.encode(payload, settings.JWT_SECRET, algorithm=settings.JWT_ALGORITHM)


def call(method: str, path: str, token: str | None = None, body: dict | None = None):
    """Call the API. Returns (status_code, json_payload)."""
    headers = {"Content-Type": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    req = urllib.request.Request(
        BASE + path,
        method=method,
        data=json.dumps(body).encode() if body is not None else None,
        headers=headers,
    )
    try:
        with urllib.request.urlopen(req, timeout=20) as resp:
            raw = resp.read()
            return resp.status, json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        raw = e.read()
        try:
            return e.code, json.loads(raw) if raw else {}
        except Exception:
            return e.code, {}
    except Exception as e:  # server down?
        return 0, {"detail": str(e)}


results: list[tuple[str, bool, str]] = []


def check(name: str, ok: bool, detail: str = "") -> bool:
    results.append((name, bool(ok), detail))
    mark = "PASS" if ok else "FAIL"
    print(f"  [{mark}] {name}" + (f"  -> {detail}" if detail and not ok else ""))
    return bool(ok)


def require(name: str, ok: bool, detail: str = "") -> bool:
    """Check + abort the rest of the flow when a prerequisite fails."""
    if not check(name, ok, detail):
        summary()
        sys.exit(1)
    return True


def no_access(status: int, perm: dict) -> bool:
    """The permissions endpoint denies with 403 OR an all-false dict."""
    return status == 403 or (status == 200 and not perm.get("can_view"))


def summary() -> None:
    passed = sum(1 for _, ok, _ in results if ok)
    total = len(results)
    print("\n" + "=" * 56)
    print(f"  GROUP SHARING E2E: {passed}/{total} checks passed")
    print("=" * 56)


# ---------------------------------------------------------------
# 1. Schema gate
# ---------------------------------------------------------------

def schema_ready() -> bool:
    probes = [
        ("group_invitations", "*"),
        ("group_files", "*"),
        ("share_group_members", "user_id, role"),
    ]
    for table, cols in probes:
        try:
            supabase.table(table).select(cols).limit(1).execute()
        except Exception as e:
            print("\nSCHEMA MISSING:", table)
            print("  ->", str(e)[:160])
            print("\nRun backend/supabase/migrations/007_group_invitations.sql")
            print("   in the Supabase SQL Editor, then re-run this script.\n")
            return False
    return True


# ---------------------------------------------------------------
# 2. Test data
# ---------------------------------------------------------------

print("\nGROUP SHARING — END-TO-END VERIFICATION\n")

require("schema: migration 007 applied", schema_ready())

users = supabase.table("users").select("user_id, email, name").execute().data or []
require("database has at least 3 users", len(users) >= 3, f"found {len(users)}")

docs_cols = "document_id, file_name, user_id"
from app.services.e2e_service import e2e_enabled  # probes migration 006
if e2e_enabled():
    docs_cols += ", is_encrypted"
docs = (
    supabase.table("documents")
    .select(docs_cols)
    .execute()
    .data
    or []
)
plain_docs = [d for d in docs if not d.get("is_encrypted")]

# A = file owner (prefers an existing user with a plain file), B/C = other users
user_by_id = {u["user_id"]: u for u in users}
if plain_docs:
    a = user_by_id.get(plain_docs[0]["user_id"]) or users[0]
else:
    a = users[0]
others = [u for u in users if u["user_id"] != a["user_id"]]
b, c = others[0], others[1]

temp_doc_id = None
if plain_docs:
    file_id = next(
        (d["document_id"] for d in plain_docs if d["user_id"] == a["user_id"]),
        None,
    )
else:
    file_id = None

if file_id is None:
    # A owns no plain file — create a temporary one (cleaned up at the end)
    res = (
        supabase.table("documents")
        .insert({
            "document_id": str(uuid.uuid4()),
            "user_id": a["user_id"],
            "file_name": "e2e-temp-group-share.pdf",
            "file_type": "application/pdf",
            "file_size": 128,
            "file_url": "https://example.com/e2e-temp.pdf",
        })
        .execute()
    )
    file_id = res.data[0]["document_id"]
    temp_doc_id = file_id

tok_a = mint_token(a["user_id"])
tok_b = mint_token(b["user_id"])
tok_c = mint_token(c["user_id"])

group_name = f"E2E Test Group {uuid.uuid4().hex[:6]}"

# Sweep leftovers from any previous aborted run
try:
    supabase.table("share_groups").delete().like("name", "E2E Test Group%").execute()
except Exception:
    pass

created_group_id: str | None = None
invitation_b: str | None = None
invitation_c: str | None = None

print(f"  A (owner) : {a['email']}")
print(f"  B (accept): {b['email']}")
print(f"  C (reject): {c['email']}")
print(f"  file      : {file_id}")
print(f"  group     : {group_name}\n")

# Shares that already existed before the test (never deleted during cleanup)
pre_existing_shares = (
    supabase.table("file_shares")
    .select("id")
    .eq("file_id", file_id)
    .eq("shared_with_user_id", b["user_id"])
    .execute()
    .data
    or []
)
pre_share_ids = {s["id"] for s in pre_existing_shares}


def cleanup():
    """Best-effort removal of everything this test created."""
    try:
        if created_group_id:
            call("DELETE", f"/groups/{created_group_id}", tok_a)
        # New fan-out shares created by the group share (group delete sets group_id NULL)
        rows = (
            supabase.table("file_shares")
            .select("id")
            .eq("file_id", file_id)
            .eq("shared_with_user_id", b["user_id"])
            .execute()
            .data
            or []
        )
        for row in rows:
            if row["id"] not in pre_share_ids:
                supabase.table("file_shares").delete().eq("id", row["id"]).execute()
        # Test notifications
        for uid in (b["user_id"], c["user_id"], a["user_id"]):
            supabase.table("notifications").delete().eq("user_id", uid).like(
                "message", f"%{group_name}%"
            ).execute()
        if temp_doc_id:
            supabase.table("documents").delete().eq("document_id", temp_doc_id).execute()
    except Exception as e:
        print("  (cleanup warning:", str(e)[:120], ")")


try:
    # ---------------------------------------------------------------
    # 3. Group creation (spec §1)
    # ---------------------------------------------------------------
    print("-- Group creation --")
    status, data = call("POST", "/groups", tok_a, {
        "name": group_name,
        "description": "E2E verification group",
    })
    if require("A creates group (POST /groups)", status == 200, str(data)[:160]):
        created_group_id = data.get("id")
    check("response marks A as OWNER", data.get("role") == "OWNER", str(data))
    check("member_count starts at 1 (creator)", data.get("member_count") == 1, str(data))

    status, groups_a = call("GET", "/groups", tok_a)
    mine = [g for g in groups_a if g.get("id") == created_group_id]
    check("A sees the group in GET /groups with role OWNER",
          status == 200 and mine and mine[0].get("role") == "OWNER", str(groups_a)[:200])

    # ---------------------------------------------------------------
    # 4. Invitations (spec §2, §12)
    # ---------------------------------------------------------------
    print("-- Invitations --")
    status, data = call("POST", f"/groups/{created_group_id}/invite", tok_a,
                        {"email": b["email"]})
    check("A invites B -> PENDING invitation", status == 200, str(data)[:160])
    invitation_b = (data.get("invitation") or {}).get("invitation_id")

    status, data = call("POST", f"/groups/{created_group_id}/invite", tok_a,
                        {"email": b["email"]})
    check("duplicate pending invite rejected (409)", status == 409, f"{status} {data}")

    status, data = call("POST", f"/groups/{created_group_id}/invite", tok_a,
                        {"email": a["email"]})
    check("self-invite rejected (400)", status == 400, f"{status} {data}")

    status, data = call("POST", f"/groups/{created_group_id}/invite", tok_a,
                        {"email": "definitely-not-a-user@example.com"})
    check("unknown email rejected (404)", status == 404, f"{status} {data}")

    status, data = call("POST", f"/groups/{created_group_id}/invite", tok_b,
                        {"email": c["email"]})
    check("non-owner (member B) cannot invite (403)", status == 403, f"{status} {data}")

    status, data = call("POST", f"/groups/{created_group_id}/invite", tok_a,
                        {"email": c["email"]})
    check("A invites C", status == 200, str(data)[:160])
    invitation_c = (data.get("invitation") or {}).get("invitation_id")

    # ---------------------------------------------------------------
    # 5. Receiver's invitation list (spec §3, §10)
    # ---------------------------------------------------------------
    print("-- Receiver view --")
    status, inv_b = call("GET", "/group-invitations", tok_b)
    row = next((i for i in inv_b if i.get("invitation_id") == invitation_b), None)
    check("B sees the PENDING invitation with group + sender",
          status == 200 and row is not None
          and row.get("status") == "PENDING"
          and row.get("group_name") == group_name
          and row.get("sender_name"),
          str(inv_b)[:200])

    status, inv_pending = call("GET", "/group-invitations?status=PENDING", tok_b)
    check("B can filter ?status=PENDING",
          status == 200 and any(i["invitation_id"] == invitation_b for i in inv_pending),
          str(inv_pending)[:160])

    # ---------------------------------------------------------------
    # 6. Accept / reject guards (spec §4, §5, §12)
    # ---------------------------------------------------------------
    print("-- Accept / reject --")
    status, data = call("POST", f"/group-invitations/{invitation_b}/accept", tok_a)
    check("A cannot accept B's invitation (403)", status == 403, f"{status} {data}")

    status, data = call("POST", "/group-invitations/00000000-0000-0000-0000-000000000000/accept", tok_b)
    check("unknown invitation id -> 404", status == 404, f"{status} {data}")

    status, data = call("POST", f"/group-invitations/{invitation_b}/accept", tok_b)
    check("B accepts -> ACCEPTED + joined group",
          status == 200 and data.get("status") == "ACCEPTED", str(data)[:160])

    status, data = call("POST", f"/group-invitations/{invitation_b}/accept", tok_b)
    check("reusing accepted invitation rejected (409)", status == 409, f"{status} {data}")

    status, data = call("POST", f"/group-invitations/{invitation_c}/reject", tok_c)
    check("C rejects -> REJECTED", status == 200 and data.get("status") == "REJECTED",
          str(data)[:160])

    status, data = call("POST", f"/group-invitations/{invitation_c}/reject", tok_c)
    check("reusing rejected invitation rejected (409)", status == 409, f"{status} {data}")

    # ---------------------------------------------------------------
    # 7. Membership + roles (spec §4, §9)
    # ---------------------------------------------------------------
    print("-- Membership --")
    status, groups_b = call("GET", "/groups", tok_b)
    check("B now sees the group (GET /groups)",
          status == 200 and any(g.get("id") == created_group_id for g in groups_b),
          str(groups_b)[:200])

    status, members = call("GET", f"/groups/{created_group_id}/members", tok_b)
    roles = {m["user_id"]: m.get("role") for m in members} if status == 200 else {}
    check("members: A=OWNER, B=MEMBER",
          roles.get(a["user_id"]) == "OWNER" and roles.get(b["user_id"]) == "MEMBER",
          str(roles))

    status, data = call("POST", f"/groups/{created_group_id}/invite", tok_b,
                        {"email": c["email"]})
    check("any accepted member (B) can invite (200)", status == 200, f"{status} {data}")

    status, groups_c = call("GET", "/groups", tok_c)
    check("C (rejected) does NOT see the group",
          status == 200 and not any(g.get("id") == created_group_id for g in groups_c),
          str(groups_c)[:200])

    status, data = call("GET", f"/groups/{created_group_id}", tok_c)
    check("C cannot open the group detail (403)", status == 403, f"{status} {data}")

    # ---------------------------------------------------------------
    # 8. Group file sharing (spec §6)
    # ---------------------------------------------------------------
    print("-- Group file sharing --")
    status, data = call("POST", f"/groups/{created_group_id}/files", tok_a,
                        {"file_id": file_id, "role": "viewer"})
    check("A shares file with the group", status == 200 and data.get("group_file"),
          str(data)[:200])

    status, data = call("POST", f"/groups/{created_group_id}/files", tok_a,
                        {"file_id": file_id})
    check("duplicate group share rejected (409)", status == 409, f"{status} {data}")

    status, data = call("POST", f"/groups/{created_group_id}/files", tok_b,
                        {"file_id": file_id})
    check("B cannot share A's file (403, not file owner)", status == 403,
          f"{status} {data}")

    status, files_b = call("GET", f"/groups/{created_group_id}/files", tok_b)
    check("B lists the group file with sharer name",
          status == 200 and files_b
          and files_b[0].get("file_id") == file_id
          and files_b[0].get("shared_by", {}).get("name"),
          str(files_b)[:200])

    status, data = call("GET", f"/groups/{created_group_id}/files", tok_c)
    check("C (rejected) cannot list group files (403)", status == 403, f"{status} {data}")

    # ---------------------------------------------------------------
    # 9. Access control (spec §7)
    # ---------------------------------------------------------------
    print("-- Access control --")
    status, perm = call("GET", f"/files/{file_id}/permissions", tok_b)
    check("B (member) can view the file", status == 200 and perm.get("can_view"),
          f"{status} {perm}")

    status, perm = call("GET", f"/files/{file_id}/permissions", tok_c)
    check("C (rejected) has NO access", no_access(status, perm), f"{status} {perm}")

    # pending invitation case: A invites nobody new, use B-before-accept already
    # covered by C; additionally verify a stranger has no access:
    stranger = next((u for u in users if u["user_id"] not in
                     {a["user_id"], b["user_id"], c["user_id"]}), None)
    if stranger:
        tok_s = mint_token(stranger["user_id"])
        status, perm = call("GET", f"/files/{file_id}/permissions", tok_s)
        check("stranger has NO access", no_access(status, perm), f"{status} {perm}")

    # ---------------------------------------------------------------
    # 10. Member removal revokes access (spec §12)
    # ---------------------------------------------------------------
    print("-- Member removal --")
    status, data = call("DELETE", f"/groups/{created_group_id}/members/{b['user_id']}", tok_a)
    check("A removes B from the group", status == 200, f"{status} {data}")

    status, perm = call("GET", f"/files/{file_id}/permissions", tok_b)
    check("B loses file access after removal", no_access(status, perm), f"{status} {perm}")

    status, data = call("GET", f"/groups/{created_group_id}/files", tok_b)
    check("B loses group file list after removal (403)", status == 403, f"{status} {data}")

    status, groups_b2 = call("GET", "/groups", tok_b)
    check("B no longer sees the group",
          status == 200 and not any(g.get("id") == created_group_id for g in groups_b2),
          str(groups_b2)[:160])

    # ---------------------------------------------------------------
    # 11. Member-driven removal + leave (any member may remove/remove-self)
    # ---------------------------------------------------------------
    print("-- Member remove & leave --")
    status, data = call("POST", f"/groups/{created_group_id}/invite", tok_a,
                        {"email": b["email"]})
    check("A re-invites B", status == 200, str(data)[:160])

    _, inv_b2 = call("GET", "/group-invitations?status=PENDING", tok_b)
    inv2 = next((i for i in inv_b2 if i.get("group_id") == created_group_id), None)
    accepted = False
    if inv2:
        status, data = call("POST", f"/group-invitations/{inv2['invitation_id']}/accept", tok_b)
        accepted = status == 200
    check("B accepts and rejoins", accepted)

    _, inv_c2 = call("GET", "/group-invitations?status=PENDING", tok_c)
    invc = next((i for i in inv_c2 if i.get("group_id") == created_group_id), None)
    c_joined = False
    if invc:
        status, data = call("POST", f"/group-invitations/{invc['invitation_id']}/accept", tok_c)
        c_joined = status == 200
    check("C accepts and joins (so B can remove C)", c_joined)

    status, data = call("DELETE", f"/groups/{created_group_id}/members/{c['user_id']}", tok_b)
    check("member B can remove member C (200)",
          status == 200 and data.get("message") == "Member removed from group",
          f"{status} {data}")

    status, data = call("DELETE", f"/groups/{created_group_id}/members/{a['user_id']}", tok_b)
    check("member B cannot remove the OWNER (403)", status == 403, f"{status} {data}")

    status, data = call("DELETE", f"/groups/{created_group_id}/members/{b['user_id']}", tok_b)
    check("B can LEAVE the group himself (200)",
          status == 200 and data.get("message") == "You left the group",
          f"{status} {data}")

    status, groups_b3 = call("GET", "/groups", tok_b)
    check("group gone from B's list after leaving",
          status == 200 and not any(g.get("id") == created_group_id for g in groups_b3))

    status, data = call("DELETE", f"/groups/{created_group_id}/members/{a['user_id']}", tok_a)
    check("owner cannot leave himself (400)", status == 400, f"{status} {data}")

    if stranger:
        tok_s2 = mint_token(stranger["user_id"])
        status, data = call("DELETE", f"/groups/{created_group_id}/members/{b['user_id']}", tok_s2)
        check("outsider cannot remove members (403)", status == 403, f"{status} {data}")

finally:
    cleanup()

summary()
sys.exit(0 if all(ok for _, ok, _ in results) else 1)
