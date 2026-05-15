#!/usr/bin/env bash
# start_all.sh  —  Launch all MCP servers + main API in separate processes
# Usage: bash start_all.sh

set -e

# Colours
RED='\033[0;31m'; GREEN='\033[0;32m'; CYAN='\033[0;36m'; NC='\033[0m'

info()    { echo -e "${CYAN}[INFO]${NC}  $*"; }
success() { echo -e "${GREEN}[OK]${NC}    $*"; }
error()   { echo -e "${RED}[ERR]${NC}   $*"; }

# ── Check .env ────────────────────────────────────────────────────────────────
if [ ! -f .env ]; then
    info "No .env found — copying from .env.example"
    cp .env.example .env
    error "Edit .env and set OPENAI_API_KEY (or ANTHROPIC_API_KEY), then re-run."
    exit 1
fi

# ── Activate venv if present ──────────────────────────────────────────────────
if [ -d "venv" ]; then
    source venv/bin/activate
    success "Virtual environment activated"
fi

export PYTHONPATH=$(pwd)

# ── Kill any leftover processes on our ports ──────────────────────────────────
for port in 8000 8100 8101 8102; do
    pid=$(lsof -ti tcp:$port 2>/dev/null || true)
    if [ -n "$pid" ]; then
        info "Killing process on port $port (PID $pid)"
        kill -9 $pid 2>/dev/null || true
    fi
done
sleep 1

# ── Start MCP Servers ─────────────────────────────────────────────────────────
info "Starting MCP Search Server on :8100"
uvicorn mcp_servers.search_server:app --host 0.0.0.0 --port 8100 --log-level warning &
SEARCH_PID=$!

info "Starting MCP Code Server on :8101"
uvicorn mcp_servers.code_server:app   --host 0.0.0.0 --port 8101 --log-level warning &
CODE_PID=$!

info "Starting MCP Data Server on :8102"
uvicorn mcp_servers.data_server:app   --host 0.0.0.0 --port 8102 --log-level warning &
DATA_PID=$!

# Give MCP servers a moment to start
sleep 2

# Verify MCP health
for name_port in "search:8100" "code:8101" "data:8102"; do
    name="${name_port%%:*}"; port="${name_port##*:}"
    if curl -sf "http://localhost:$port/health" > /dev/null; then
        success "MCP $name server healthy"
    else
        error "MCP $name server not responding on :$port"
    fi
done

# ── Start Main API ─────────────────────────────────────────────────────────────
info "Starting Main API on :8000"
uvicorn main:app --host 0.0.0.0 --port 8000 --reload --log-level info &
API_PID=$!
sleep 3

if curl -sf "http://localhost:8000/health" > /dev/null; then
    success "Main API healthy"
else
    error "Main API not responding"
fi

echo ""
echo -e "${GREEN}═══════════════════════════════════════════════════${NC}"
echo -e "${GREEN}  MCP Agentic System is running!${NC}"
echo -e "${GREEN}═══════════════════════════════════════════════════${NC}"
echo ""
echo -e "  📚 API Docs    : ${CYAN}http://localhost:8000/docs${NC}"
echo -e "  ❤️  Health      : ${CYAN}http://localhost:8000/health${NC}"
echo -e "  🔍 MCP Search  : ${CYAN}http://localhost:8100/health${NC}"
echo -e "  ⚡ MCP Code    : ${CYAN}http://localhost:8101/health${NC}"
echo -e "  🗄️  MCP Data    : ${CYAN}http://localhost:8102/health${NC}"
echo ""
echo -e "  Quick test:"
echo -e "  ${CYAN}curl -X POST http://localhost:8000/tasks \\${NC}"
echo -e "  ${CYAN}     -H 'Content-Type: application/json' \\${NC}"
echo -e "  ${CYAN}     -d '{\"query\": \"Explain LangGraph state machines\"}'${NC}"
echo ""
echo "  Press Ctrl+C to stop all services."
echo ""

# ── Wait & cleanup ─────────────────────────────────────────────────────────────
trap "echo ''; info 'Stopping all services...'; kill $SEARCH_PID $CODE_PID $DATA_PID $API_PID 2>/dev/null; success 'All services stopped.'" INT TERM
wait
