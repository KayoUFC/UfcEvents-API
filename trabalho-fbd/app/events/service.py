import psycopg2.extensions
from fastapi import HTTPException

from app.events import repository
from app.events.schemas import EventCreate, EventStatus, EventUpdate


def list_events(
    conn: psycopg2.extensions.connection,
    status: EventStatus | None,
    limit: int,
    offset: int,
) -> list[dict]:
    status_value = status.value if status is not None else None
    return repository.list_events(conn, status=status_value, limit=limit, offset=offset)


def get_event(conn: psycopg2.extensions.connection, event_id: int) -> dict:
    event = repository.get_event_by_id(conn, event_id)
    if event is None:
        raise HTTPException(status_code=404, detail=f"Event {event_id} not found")
    return event


def _validate_fks(conn: psycopg2.extensions.connection, data: dict) -> None:
    fk_map = {
        "organizador_id": "usuario",
        "categoria_id": "categoria",
        "local_id": "local",
    }
    for field, table in fk_map.items():
        if field in data and not repository.check_fk_exists(conn, table, data[field]):
            raise HTTPException(status_code=422, detail=f"{field} {data[field]} not found")


def create_event(conn: psycopg2.extensions.connection, data: EventCreate) -> dict:
    payload = data.model_dump()
    payload["status"] = payload["status"].value if isinstance(payload["status"], EventStatus) else payload["status"]
    _validate_fks(conn, payload)
    return repository.create_event(conn, payload)


def update_event(conn: psycopg2.extensions.connection, event_id: int, data: EventUpdate) -> dict:
    payload = data.model_dump(exclude_unset=True)
    if not payload:
        raise HTTPException(status_code=422, detail="At least one field must be provided")

    if "status" in payload and isinstance(payload["status"], EventStatus):
        payload["status"] = payload["status"].value

    _validate_fks(conn, payload)

    if "data_hora_inicio" in payload or "data_hora_fim" in payload:
        current = get_event(conn, event_id)
        inicio = payload.get("data_hora_inicio", current["data_hora_inicio"])
        fim = payload.get("data_hora_fim", current["data_hora_fim"])
        if fim <= inicio:
            raise HTTPException(
                status_code=422, detail="data_hora_fim must be after data_hora_inicio"
            )

    updated = repository.update_event(conn, event_id, payload)
    if updated is None:
        raise HTTPException(status_code=404, detail=f"Event {event_id} not found")
    return updated


def delete_event(conn: psycopg2.extensions.connection, event_id: int) -> None:
    deleted = repository.delete_event(conn, event_id)
    if not deleted:
        raise HTTPException(status_code=404, detail=f"Event {event_id} not found")
