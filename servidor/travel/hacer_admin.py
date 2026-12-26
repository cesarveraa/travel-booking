"""Da permiso de administrador a una cuenta: python -m travel.hacer_admin correo@ejemplo.com"""

import sys

from sqlalchemy import update
from sqlalchemy.orm import Session

from .base import motor
from .modelos import Cuenta

if len(sys.argv) != 2:
    sys.exit(__doc__)
with Session(motor()) as base:
    if not base.execute(update(Cuenta).where(Cuenta.correo == sys.argv[1].strip().lower()).values(admin=True)).rowcount:
        sys.exit("No hay una cuenta con ese correo.")
    base.commit()
print("Listo.")
