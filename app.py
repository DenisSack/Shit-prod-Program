import os

from shift_app import create_app

app = create_app()


if __name__ == "__main__":
    # Production friendly: host/port/ debug via env
    host = os.getenv("FLASK_HOST", "0.0.0.0")
    port = int(os.getenv("PORT", "5000"))
    debug = os.getenv("FLASK_DEBUG", "0") == "1"
    app.run(host=host, port=port, debug=debug)

