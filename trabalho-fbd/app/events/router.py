from fastapi import APIRouter, Depends, Query, Response

from app.dependencies import get_db_conn
from app.events import service
from app.events.schemas import EventCreate, EventResponse, EventStatus, EventUpdate

router = APIRouter()


@router.get("", response_model=list[EventResponse])
def list_events_route(
    status: EventStatus | None = Query(None),
    limit: int = Query(20, ge=1, le=100),
    offset: int = Query(0, ge=0),
    conn=Depends(get_db_conn),
):
    return service.list_events(conn, status=status, limit=limit, offset=offset)


@router.get("/{event_id}", response_model=EventResponse)
def get_event_route(event_id: int, conn=Depends(get_db_conn)):
    return service.get_event(conn, event_id)


@router.post("", response_model=EventResponse, status_code=201)
def create_event_route(data: EventCreate, conn=Depends(get_db_conn)):
    return service.create_event(conn, data)


@router.patch("/{event_id}", response_model=EventResponse)
def update_event_route(event_id: int, data: EventUpdate, conn=Depends(get_db_conn)):
    return service.update_event(conn, event_id, data)


@router.delete("/{event_id}", status_code=204)
def delete_event_route(event_id: int, conn=Depends(get_db_conn)):
    service.delete_event(conn, event_id)
    return Response(status_code=204)
