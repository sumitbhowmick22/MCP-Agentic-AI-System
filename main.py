"""
main.py  —  FastAPI application entry point

Start full system:
  uvicorn main:app --reload --port 8000

MCP servers (separate terminals):
  uvicorn mcp_servers.search_server:app --port 8100
  uvicorn mcp_servers.code_server:app   --port 8101
  uvicorn mcp_servers.data_server:app   --port 8102
"""
from __future__ import annotations
import time
from contextlib import asynccontextmanager
import structlog
from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from api.routers import task_router, agent_router, mcp_router, system_router
from config import get_settings

logger   = structlog.get_logger(__name__)
settings = get_settings()

@asynccontextmanager
async def lifespan(app: FastAPI):
    logger.info("app.starting", name=settings.app_name, version=settings.app_version)
    try:
        from graph.agent_graph import get_agent_graph
        get_agent_graph()
        logger.info("app.agents_initialized")
    except Exception as e:
        logger.warning("app.agent_prewarm_failed", error=str(e))
    yield
    try:
        from mcp_servers import get_mcp_registry
        await get_mcp_registry().close_all()
    except Exception:
        pass
    logger.info("app.shutdown")

app = FastAPI(
    title=settings.app_name,
    version=settings.app_version,
    description="MCP Agentic AI System — LangChain + LangGraph + MCP + A2A + FastAPI",
    lifespan=lifespan,
    docs_url="/docs",
    redoc_url="/redoc",
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.cors_origins,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

@app.middleware("http")
async def log_requests(request: Request, call_next):
    start    = time.monotonic()
    response = await call_next(request)
    latency  = int((time.monotonic() - start) * 1000)
    logger.info("http.request", method=request.method,
                path=request.url.path, status=response.status_code, ms=latency)
    response.headers["X-Response-Time-Ms"] = str(latency)
    return response

@app.exception_handler(Exception)
async def global_exception_handler(request: Request, exc: Exception):
    logger.error("unhandled_exception", path=request.url.path, error=str(exc))
    return JSONResponse(status_code=500, content={
        "error": "Internal server error",
        "detail": str(exc) if settings.debug else "Contact support",
    })

app.include_router(system_router)
app.include_router(task_router)
app.include_router(agent_router)
app.include_router(mcp_router)

@app.get("/", include_in_schema=False)
async def root():
    return {"name": settings.app_name, "version": settings.app_version,
            "docs": "/docs", "health": "/health", "status": "running"}
