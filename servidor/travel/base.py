"""Conexión a PostgreSQL y el reloj del servidor."""

import os
from collections.abc import Iterator
from datetime import date, datetime, timedelta, timezone
from functools import lru_cache
from typing import Annotated

from fastapi import Depends
from sqlalchemy import Engine, create_engine
from sqlalchemy.orm import Session

LA_PAZ = timezone(timedelta(hours=-4))


@lru_cache
def motor() -> Engine:
    return create_engine(os.environ["BASE_URL"], pool_pre_ping=True, pool_size=10, max_overflow=10)


def sesion_base() -> Iterator[Session]:
    with Session(motor(), expire_on_commit=False) as s:
        yield s


Base = Annotated[Session, Depends(sesion_base)]


def ahora() -> datetime:
    return datetime.now(LA_PAZ)


def hoy() -> date:
    return ahora().date()
