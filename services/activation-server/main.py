"""Apex OS Activation Server Main Application.

Self-hostable, high-performance licensing authority for Apex OS.
"""

import argparse
import os
import sys
from contextlib import asynccontextmanager
from fastapi import FastAPI
from fastapi.responses import HTMLResponse, RedirectResponse
from fastapi.middleware.cors import CORSMiddleware
import uvicorn

# Ensure repository paths are configured
SERVER_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.dirname(os.path.dirname(SERVER_DIR))
PKG_PATH = os.path.join(REPO_ROOT, "packages", "apex-licensing")

if SERVER_DIR not in sys.path:
    sys.path.insert(0, SERVER_DIR)
if PKG_PATH not in sys.path:
    sys.path.insert(0, PKG_PATH)

from database import init_db
import api.v1 as api_v1


@asynccontextmanager
async def lifespan(app: FastAPI):
    """Initialize database and Ed25519 cryptographic keys on server startup."""
    priv, pub = init_db()
    api_v1.SERVER_PRIVATE_SEED = priv
    api_v1.SERVER_PUBLIC_KEY = pub
    print(f"[*] Apex Activation Server initialized.")
    print(f"[*] Public Key (Hex): {pub.hex()}")
    yield


app = FastAPI(
    title="Apex OS Activation Server",
    description="Cryptographic licensing and device registration authority for Apex OS",
    version="1.0.0",
    lifespan=lifespan,
)


# Mount API Router
app.include_router(api_v1.router, prefix="/api/v1", tags=["Licensing API v1"])


@app.get("/", include_in_schema=False)
def root():
    """Redirect root to admin console."""
    return RedirectResponse(url="/admin")


@app.get("/admin", response_class=HTMLResponse, include_in_schema=False)
def serve_admin():
    """Serve the static Admin Dashboard UI."""
    admin_html_path = os.path.join(SERVER_DIR, "admin", "index.html")
    with open(admin_html_path, "r", encoding="utf-8") as f:
        content = f.read()
    return HTMLResponse(content=content)


@app.get("/health")
def health_check():
    """Service health probe endpoint."""
    return {"status": "healthy", "service": "apex-activation-server"}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Apex OS Activation Server")
    parser.add_argument("--host", default="0.0.0.0", help="Binding IP host")
    parser.add_argument("--port", type=int, default=8000, help="Listening TCP port")
    parser.add_argument("--reload", action="store_true", help="Enable hot reload")
    args = parser.parse_args()

    uvicorn.run("main:app", host=args.host, port=args.port, reload=args.reload)
