import os

import pytest

os.environ["DB_URL"] = "sqlite://"

import app as backend  # noqa: E402


@pytest.fixture
def client():
    with backend.app.app_context():
        backend.db.drop_all()
        backend.db.create_all()
    return backend.app.test_client()
