import psycopg2.extensions
from psycopg2.extras import RealDictCursor

_FK_TABLE_ALLOWLIST = {"usuario", "categoria", "local"}


def list_events(
    conn: psycopg2.extensions.connection,
    *,
    status: str | None,
    limit: int,
    offset: int,
) -> list[dict]:
    with conn.cursor(cursor_factory=RealDictCursor) as cur:
        if status is not None:
            cur.execute(
                """
                SELECT * FROM evento
                WHERE status = %s
                ORDER BY id
                LIMIT %s OFFSET %s
                """,
                (status, limit, offset),
            )
        else:
            cur.execute(
                """
                SELECT * FROM evento
                ORDER BY id
                LIMIT %s OFFSET %s
                """,
                (limit, offset),
            )
        return cur.fetchall()


def get_event_by_id(conn: psycopg2.extensions.connection, event_id: int) -> dict | None:
    with conn.cursor(cursor_factory=RealDictCursor) as cur:
        cur.execute("SELECT * FROM evento WHERE id = %s", (event_id,))
        return cur.fetchone()


def create_event(conn: psycopg2.extensions.connection, data: dict) -> dict:
    columns = list(data.keys())
    values = [data[c] for c in columns]
    placeholders = ", ".join(["%s"] * len(columns))
    column_list = ", ".join(columns)
    with conn.cursor(cursor_factory=RealDictCursor) as cur:
        cur.execute(
            f"INSERT INTO evento ({column_list}) VALUES ({placeholders}) RETURNING *",
            values,
        )
        row = cur.fetchone()
        conn.commit()
        return row


def update_event(conn: psycopg2.extensions.connection, event_id: int, data: dict) -> dict | None:
    if not data:
        return get_event_by_id(conn, event_id)

    set_clause = ", ".join(f"{field} = %s" for field in data)
    values = list(data.values())
    values.append(event_id)

    with conn.cursor(cursor_factory=RealDictCursor) as cur:
        cur.execute(
            f"UPDATE evento SET {set_clause} WHERE id = %s RETURNING *",
            values,
        )
        row = cur.fetchone()
        conn.commit()
        return row


def delete_event(conn: psycopg2.extensions.connection, event_id: int) -> bool:
    with conn.cursor() as cur:
        cur.execute("DELETE FROM evento WHERE id = %s", (event_id,))
        deleted = cur.rowcount > 0
        conn.commit()
        return deleted


def check_fk_exists(conn: psycopg2.extensions.connection, table: str, record_id: int) -> bool:
    if table not in _FK_TABLE_ALLOWLIST:
        raise ValueError(f"Invalid table for FK check: {table}")
    with conn.cursor() as cur:
        cur.execute(f"SELECT 1 FROM {table} WHERE id = %s", (record_id,))
        return cur.fetchone() is not None
