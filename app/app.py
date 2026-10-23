import os
from flask import Flask

app = Flask(__name__)
VERSION = os.environ.get("APP_VERSION", "local")

@app.route("/")
def hello():
    return f"<h1>Hello, World!</h1><p>version: {VERSION}</p>"

@app.route("/healthz")
def health():
    return "ok"
