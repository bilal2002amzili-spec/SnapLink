from alembic import context

from snaplink.config import get_settings
from snaplink.db import Base, engine
from snaplink.logs import setup_logging

setup_logging(get_settings().log_level)

with engine.connect() as connection:
    context.configure(connection=connection, target_metadata=Base.metadata)
    with context.begin_transaction():
        context.run_migrations()
