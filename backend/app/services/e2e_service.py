"""
End-to-end encryption capability probe.

Migration 006 adds the encryption columns. The backend must keep
working identically BEFORE the migration is applied, so every code
path that touches the new columns first asks this module whether
they exist. Result is cached briefly so a migration can be applied
without restarting the server.
"""
import time
from app.database import supabase

_TTL_SECONDS = 30
_cache = {"value": None, "ts": 0.0}


def e2e_enabled() -> bool:
    """Return True when the encryption columns from migration 006 exist."""
    now = time.time()
    if _cache["value"] is not None and (now - _cache["ts"]) < _TTL_SECONDS:
        return _cache["value"]

    try:
        supabase.table("users").select("encryption_salt").limit(1).execute()
        value = True
    except Exception:
        value = False

    _cache["value"] = value
    _cache["ts"] = now
    return value


def reset_probe_cache() -> None:
    """Force the next call to re-probe (mainly for tests)."""
    _cache["value"] = None
    _cache["ts"] = 0.0
