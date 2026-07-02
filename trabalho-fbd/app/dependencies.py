from app.database import get_connection, release_connection


def get_db_conn():
    conn = get_connection()
    try:
        yield conn
    finally:
        release_connection(conn)
