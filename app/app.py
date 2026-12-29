"""Notes API. Runs on the app server and stores data in Azure SQL."""
import os
from functools import lru_cache

from flask import Flask, jsonify, request

app = Flask(__name__)

CREATE_TABLE = """
IF OBJECT_ID('dbo.notes', 'U') IS NULL
CREATE TABLE dbo.notes (
    id INT IDENTITY(1,1) PRIMARY KEY,
    body NVARCHAR(500) NOT NULL,
    created_at DATETIME2 NOT NULL DEFAULT SYSUTCDATETIME()
)
"""


@lru_cache(maxsize=1)
def sql_password() -> str:
    """Read the password from Key Vault with the VM's managed identity."""
    from azure.identity import DefaultAzureCredential
    from azure.keyvault.secrets import SecretClient

    client = SecretClient(os.environ["KEY_VAULT_URL"], DefaultAzureCredential())
    return client.get_secret("sql-password").value


def connect():
    import pymssql

    return pymssql.connect(
        server=os.environ["SQL_SERVER"],
        user=os.environ["SQL_USER"],
        password=sql_password(),
        database=os.environ["SQL_DATABASE"],
        login_timeout=5,
        timeout=10,
        autocommit=True,
        encryption="require",
    )


def run(sql: str, params: tuple = ()) -> list[tuple]:
    with connect() as connection, connection.cursor() as cursor:
        cursor.execute(CREATE_TABLE)
        cursor.execute(sql, params)
        return cursor.fetchall() if cursor.description else []


def to_note(row: tuple) -> dict:
    return {"id": row[0], "body": row[1], "created_at": row[2].isoformat()}


@app.get("/")
def index():
    return jsonify(service="notes", tiers=["web", "app", "data"])


@app.get("/health")
def health():
    """Healthy only when the database answers, so it tests all three tiers."""
    try:
        run("SELECT 1")
    except Exception:
        app.logger.exception("Database check failed")
        return jsonify(status="error", database="unreachable"), 503
    return jsonify(status="ok", database="ok")


@app.get("/notes")
def list_notes():
    rows = run("SELECT TOP 100 id, body, created_at FROM dbo.notes ORDER BY id DESC")
    return jsonify([to_note(row) for row in rows])


@app.post("/notes")
def add_note():
    payload = request.get_json(silent=True)
    body = payload.get("body") if isinstance(payload, dict) else None
    if not isinstance(body, str) or not 1 <= len(body.strip()) <= 500:
        return jsonify(error="body must be 1 to 500 characters"), 400
    rows = run(
        "INSERT INTO dbo.notes (body) "
        "OUTPUT INSERTED.id, INSERTED.body, INSERTED.created_at VALUES (%s)",
        (body.strip(),),
    )
    return jsonify(to_note(rows[0])), 201
