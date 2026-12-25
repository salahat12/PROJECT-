"""Import every module's models so Alembic and tests see the full schema."""
from app.db.base import Base  # noqa: F401
from app.modules.identity import models  # noqa: F401
from app.modules.notifications import models as _notification_models  # noqa: F401
from app.modules.ratings import models as _rating_models  # noqa: F401
from app.modules.rides import models as _rides_models  # noqa: F401
