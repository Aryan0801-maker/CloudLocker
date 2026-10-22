from fastapi import Request, status
from fastapi.responses import JSONResponse
from starlette.middleware.base import BaseHTTPMiddleware
from datetime import datetime, timedelta
from typing import Dict, Tuple

class RateLimiterMiddleware(BaseHTTPMiddleware):
    def __init__(self, app, max_requests: int = 10, window_seconds: int = 60):
        super().__init__(app)
        self.max_requests = max_requests
        self.window_seconds = window_seconds
        self.requests: Dict[str, Tuple[int, datetime]] = {}

    async def dispatch(self, request: Request, call_next):
        # Always let OPTIONS preflight requests through so CORS middleware handles them
        if request.method == "OPTIONS":
            return await call_next(request)

        if request.url.path == "/auth/login" and request.method == "POST":
            client_ip = request.client.host if request.client else "unknown"
            
            # Simple cleanup
            now = datetime.now()
            to_delete = [ip for ip, (count, first_req) in self.requests.items() 
                        if now - first_req > timedelta(seconds=self.window_seconds)]
            for ip in to_delete:
                del self.requests[ip]

            if client_ip in self.requests:
                count, first_req = self.requests[client_ip]
                if now - first_req < timedelta(seconds=self.window_seconds):
                    if count >= self.max_requests:
                        return JSONResponse(
                            status_code=status.HTTP_429_TOO_MANY_REQUESTS, 
                            content={"detail": "Too many requests. Please try again later."}
                        )
                    self.requests[client_ip] = (count + 1, first_req)
                else:
                    self.requests[client_ip] = (1, now)
            else:
                self.requests[client_ip] = (1, now)

        response = await call_next(request)
        return response
