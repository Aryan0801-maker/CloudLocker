from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from starlette.middleware.base import BaseHTTPMiddleware
import traceback
from app.config import settings
from app.middleware.rate_limiter import RateLimiterMiddleware

from app.auth.router import router as auth_router
from app.documents.router import router as documents_router
from app.folders.router import router as folders_router
from app.sharing.router import router as sharing_router
from app.sharing.roles_router import router as roles_router
from app.notifications.router import router as notifications_router
from app.logs.router import router as logs_router
from app.file_sharing.router import router as file_sharing_router
from app.file_sharing.groups_router import router as groups_router
from app.file_sharing.group_invitations_router import router as group_invitations_router

app = FastAPI(
    title="Cloud-Based Digital Locker API",
    version="1.0.0",
    docs_url="/docs"
)


class ExceptionSafetyMiddleware(BaseHTTPMiddleware):
    """
    Innermost guard: turn unexpected exceptions into a JSON 500 response
    *inside* the middleware stack. Without this, an unhandled exception
    escapes CORSMiddleware, the response loses its Access-Control-Allow-*
    headers, and the browser reports a misleading net::ERR_FAILED
    "CORS error" instead of the real server-side message.
    """

    async def dispatch(self, request, call_next):
        try:
            return await call_next(request)
        except Exception as exc:  # noqa: BLE001 - deliberate catch-all
            traceback.print_exc()
            return JSONResponse(
                status_code=500,
                content={"detail": f"Internal server error: {exc}"},
            )


# Middleware order (last added = outermost):
#   CORS (outermost, answers preflights) > rate limiter > safety guard
# The guard is added FIRST so it sits closest to the app.
app.add_middleware(ExceptionSafetyMiddleware)

# Rate limiter added first → runs last (innermost)
app.add_middleware(RateLimiterMiddleware, max_requests=10, window_seconds=60)

# CORS added last → runs first (outermost), so preflight OPTIONS
# requests are handled before any other middleware touches them.
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.cors_origins_list,
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
    expose_headers=["*"],
)

app.include_router(auth_router)
app.include_router(documents_router)
app.include_router(folders_router)
app.include_router(sharing_router)
app.include_router(roles_router)
app.include_router(notifications_router)
app.include_router(logs_router)
app.include_router(file_sharing_router)
app.include_router(groups_router)
app.include_router(group_invitations_router)

@app.on_event("startup")
async def startup_event():
    pass

@app.get("/health", tags=["system"])
async def health_check():
    return {"status": "ok"}
