# MCP Agentic AI System

Production-ready multi-agent AI backend using **Python · FastAPI · MCP Servers · LangChain · LangGraph · A2A Protocol**.

## Architecture

```
User Request
     │
     ▼
FastAPI :8000
     │
     ▼
LangGraph Pipeline (StateGraph)
     │
     ▼
Orchestrator Agent ──A2A──► Researcher │ Coder │ Analyst │ Writer │ Critic
                                        │
                                  LangChain ReAct
                                        │
                                  MCP Tool Layer
                              ┌─────┬──────┬──────┐
                           Search  Code   Data   (plug-in)
                           :8100  :8101  :8102
```

## Quick Start

```bash
# 1. Install
python -m venv venv && source venv/bin/activate
pip install -r requirements.txt

# 2. Configure
cp .env.example .env
# → set GROQ_API_KEY  (get free key at console.groq.com)

# 3. Start everything
bash start_all.sh

# 4. Submit a task
curl -X POST http://localhost:8000/tasks \
  -H "Content-Type: application/json" \
  -d '{"query": "Build a Python REST API with authentication"}'

# 5. API Docs
open http://localhost:8000/docs
```

## Manual Start (separate terminals)

```bash
PYTHONPATH=. uvicorn mcp_servers.search_server:app --port 8100 &
PYTHONPATH=. uvicorn mcp_servers.code_server:app   --port 8101 &
PYTHONPATH=. uvicorn mcp_servers.data_server:app   --port 8102 &
PYTHONPATH=. uvicorn main:app --port 8000 --reload
```

## Docker

```bash
cp .env.example .env   # fill in API keys
docker-compose up --build
```

## API Endpoints

| Method | Path | Description |
|--------|------|-------------|
| POST | /tasks | Submit task → full agent pipeline |
| POST | /tasks/stream | SSE streaming execution |
| GET | /tasks | List recent tasks |
| GET | /tasks/{id} | Get task by ID |
| GET | /agents | Agent registry |
| GET | /agents/metrics | Runtime metrics |
| GET | /mcp/servers | MCP server status |
| GET | /mcp/tools | All available tools |
| GET | /health | Health check |
| GET | /docs | Swagger UI |

## Run Tests

```bash
pytest tests/ -v --asyncio-mode=auto
```

## Project Structure

```
mcp_agentic_system/
├── main.py                      FastAPI app + lifespan
├── config/settings.py           Pydantic settings
├── api/
│   ├── schemas.py               All Pydantic models (A2A, MCP, Task)
│   ├── routers.py               FastAPI route handlers
│   └── task_service.py          Task lifecycle + graph invocation
├── agents/
│   ├── base_agent.py            BaseAgent (ReAct + A2A handler)
│   ├── specialist_agents.py     Researcher, Coder, Analyst, Writer, Critic
│   └── orchestrator_agent.py   Master planner + A2A delegator
├── graph/
│   └── agent_graph.py           LangGraph StateGraph + node definitions
├── mcp_servers/
│   ├── mcp_client.py            MCP JSON-RPC 2.0 client + registry
│   ├── search_server.py         MCP Search Server (:8100)
│   ├── code_server.py           MCP Code Server   (:8101)
│   └── data_server.py           MCP Data Server   (:8102)
├── tools/
│   └── langchain_tools.py       LangChain tools → MCP server calls
├── tests/test_system.py         Full test suite
├── docker-compose.yml
├── Dockerfile
├── start_all.sh
└── requirements.txt
```

## How A2A Works

The Orchestrator sends `A2AMessage` envelopes to each specialist agent:

```python
message = A2AMessage(
    from_agent = AgentRole.ORCHESTRATOR,
    to_agent   = AgentRole.RESEARCHER,
    task_id    = task_id,
    payload    = {"task": "Research LangGraph", "context": {...}},
)
response = await researcher_agent.handle_a2a(message)
# → A2AResponse(success=True, result={output, tool_calls, latency_ms})
```

## How LangGraph Works

The StateGraph fans out to whichever agents the plan requires, collects results, optionally runs a Critic review, then synthesises the final answer — all with checkpointed state per session_id.

## Adding a New MCP Tool Server

1. Create `mcp_servers/my_server.py` with JSON-RPC `tools/list` + `tools/call`
2. Register in `mcp_servers/mcp_client.py` → `get_mcp_registry()`
3. Add LangChain wrappers in `tools/langchain_tools.py`
4. Assign to agent tool lists
5. Add service to `docker-compose.yml`
