from datetime import datetime
from enum import Enum

from pydantic import BaseModel, ConfigDict, Field, model_validator


class EventStatus(str, Enum):
    PLANEJADO = "planejado"
    CONFIRMADO = "confirmado"
    EM_ANDAMENTO = "em_andamento"
    FINALIZADO = "finalizado"
    CANCELADO = "cancelado"


class EventCreate(BaseModel):
    nome: str = Field(min_length=1, max_length=200)
    descricao: str | None = None
    data_hora_inicio: datetime
    data_hora_fim: datetime
    status: EventStatus = EventStatus.PLANEJADO
    organizador_id: int
    categoria_id: int
    local_id: int

    @model_validator(mode="after")
    def fim_after_inicio(self):
        if self.data_hora_fim <= self.data_hora_inicio:
            raise ValueError("data_hora_fim must be after data_hora_inicio")
        return self


class EventUpdate(BaseModel):
    nome: str | None = Field(default=None, max_length=200)
    descricao: str | None = None
    data_hora_inicio: datetime | None = None
    data_hora_fim: datetime | None = None
    status: EventStatus | None = None
    organizador_id: int | None = None
    categoria_id: int | None = None
    local_id: int | None = None

    @model_validator(mode="after")
    def fim_after_inicio(self):
        if (
            self.data_hora_inicio is not None
            and self.data_hora_fim is not None
            and self.data_hora_fim <= self.data_hora_inicio
        ):
            raise ValueError("data_hora_fim must be after data_hora_inicio")
        return self


class EventResponse(BaseModel):
    id: int
    nome: str
    descricao: str | None
    data_hora_inicio: datetime
    data_hora_fim: datetime
    status: EventStatus
    organizador_id: int
    categoria_id: int
    local_id: int

    model_config = ConfigDict(from_attributes=True)
