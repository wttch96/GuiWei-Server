"""开发入口：python run.py"""
import os
from threading import Thread

from werkzeug.serving import make_server
from app import create_app

app = create_app()
_wsgi_app = app.wsgi_app


def local_app(environ, start_response):
    environ["guiwei.local_management"] = True
    return _wsgi_app(environ, start_response)


if __name__ == "__main__":
    host = "127.0.0.1"
    if app.config["SERVE_FRONTEND"]:
        app.wsgi_app = local_app
    else:
        management_server = make_server("127.0.0.1", 5556, local_app, threaded=True)
        Thread(target=management_server.serve_forever, daemon=True).start()
        host = os.getenv("HOST", "127.0.0.1")
    app.run(host=host, port=int(os.getenv("PORT", "5555")), debug=False)
