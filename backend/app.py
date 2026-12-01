import logging
import threading
from os import environ

from flask import Flask, jsonify, make_response, request
from flask_sqlalchemy import SQLAlchemy
from sqlalchemy import select, text
from sqlalchemy.exc import IntegrityError, SQLAlchemyError

MESSAGE_MAX_LENGTH = 80

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s: %(message)s")
logger = logging.getLogger("hello-distr")

app = Flask(__name__)
app.config["SQLALCHEMY_DATABASE_URI"] = environ["DB_URL"]
app.config["SQLALCHEMY_ENGINE_OPTIONS"] = {"pool_pre_ping": True}

db = SQLAlchemy(app)


class Message(db.Model):
    __tablename__ = "messages"

    id = db.Column(db.Integer, primary_key=True)
    text = db.Column(db.String(MESSAGE_MAX_LENGTH), unique=True, nullable=False)


_schema_lock = threading.Lock()
_schema_ready = False


def ensure_schema():
    """Create the tables once. Retried on every request until the database is reachable."""
    global _schema_ready
    if _schema_ready:
        return
    with _schema_lock:
        if _schema_ready:
            return
        try:
            db.create_all()
            _schema_ready = True
        except SQLAlchemyError:
            logger.exception("database schema initialization failed")
            db.session.rollback()


@app.before_request
def before_request():
    ensure_schema()


@app.after_request
def after_request(response):
    response.headers["Access-Control-Allow-Origin"] = "*"
    response.headers["Access-Control-Allow-Headers"] = "Content-Type,Authorization"
    response.headers["Access-Control-Allow-Methods"] = "GET,POST,OPTIONS"
    return response


@app.get("/health")
def health():
    try:
        db.session.execute(text("SELECT 1"))
    except SQLAlchemyError as e:
        db.session.rollback()
        logger.warning("health check failed: %s", e)
        return make_response(
            jsonify({"status": "unhealthy", "database": "disconnected", "error": str(e)}), 500
        )
    return jsonify({"status": "healthy", "database": "connected"})


@app.get("/latest-message")
def latest_message():
    try:
        msg = db.session.scalars(select(Message).order_by(Message.id.desc()).limit(1)).first()
    except SQLAlchemyError:
        db.session.rollback()
        logger.exception("failed to read latest message")
        return make_response(jsonify({"message": "error getting message"}), 500)
    return make_response(msg.text if msg else "hello distr!", 200)


@app.post("/messages")
def create_message():
    data = request.get_json(silent=True)
    message_text = data.get("text") if isinstance(data, dict) else None
    if not isinstance(message_text, str) or not message_text.strip():
        return make_response(jsonify({"message": "field 'text' is required"}), 400)
    if len(message_text) > MESSAGE_MAX_LENGTH:
        return make_response(
            jsonify({"message": f"field 'text' must be at most {MESSAGE_MAX_LENGTH} characters"}),
            400,
        )

    try:
        db.session.add(Message(text=message_text))
        db.session.commit()
    except IntegrityError:
        db.session.rollback()
        return make_response(jsonify({"message": "message already exists"}), 409)
    except SQLAlchemyError:
        db.session.rollback()
        logger.exception("failed to create message")
        return make_response(jsonify({"message": "error creating message"}), 500)
    return make_response(jsonify({}), 201)
