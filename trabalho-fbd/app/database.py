import os

import psycopg2
import psycopg2.extensions
import psycopg2.pool
from dotenv import load_dotenv

load_dotenv()

_pool = psycopg2.pool.ThreadedConnectionPool(
    minconn=int(os.getenv("DB_POOL_MIN", "1")),
    maxconn=int(os.getenv("DB_POOL_MAX", "10")),
    host=os.getenv("DB_HOST", "localhost"),
    port=os.getenv("DB_PORT", "5432"),
    dbname=os.getenv("DB_NAME", "ufcevents"),
    user=os.getenv("DB_USER", "postgres"),
    password=os.getenv("DB_PASSWORD", "postgres"),
)


def get_connection() -> psycopg2.extensions.connection:
    return _pool.getconn()


def release_connection(conn) -> None:
    _pool.putconn(conn)
