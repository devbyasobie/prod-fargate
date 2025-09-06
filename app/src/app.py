from flask import Flask, jsonify, request
from sqlalchemy import select
from .db import SessionLocal, engine
from .models import Base, Item

def create_app():
    app = Flask(__name__)

    # Ensure tables exist
    Base.metadata.create_all(bind=engine)

    @app.get("/health")
    def health():
        return jsonify({"status": "ok"}), 200

    @app.get("/items")
    def list_items():
        with SessionLocal() as session:
            items = session.scalars(select(Item)).all()
            return jsonify([
                {"id": i.id, "name": i.name, "created_at": i.created_at.isoformat() if i.created_at else None}
                for i in items
            ]), 200

    @app.post("/items")
    def create_item():
        data = request.get_json(force=True, silent=True) or {}
        name = data.get("name")
        if not name or not isinstance(name, str):
            return jsonify({"error": "name is required"}), 400

        with SessionLocal() as session:
            item = Item(name=name.strip())
            session.add(item)
            session.commit()
            session.refresh(item)
            return jsonify({
                "id": item.id,
                "name": item.name,
                "created_at": item.created_at.isoformat() if item.created_at else None
            }), 201

    return app