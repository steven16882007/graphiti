@echo off
REM Set Neo4j environment variables
set NEO4J_URI=bolt://localhost:7687
set NEO4J_USER=neo4j
set NEO4J_PASSWORD=password

REM Start the MCP server
python "%~dp0mcp_server\graphiti_mcp_server.py" --transport stdio
