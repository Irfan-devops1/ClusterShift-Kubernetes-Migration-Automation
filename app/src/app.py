from flask import Flask, jsonify
import os
import psycopg2

app = Flask(__name__)

CLUSTER_NAME = os.getenv("CLUSTER_NAME", "unknown")


@app.route("/")
def home():
    return jsonify({
        "application": "ClusterShift",
        "message": "Kubernetes Cluster Migration Lab",
        "cluster": CLUSTER_NAME,
        "status": "Running"
    })


@app.route("/health")
def health():
    return jsonify({"status": "healthy"}), 200


@app.route("/database")
def database():
    try:
        conn = psycopg2.connect(
            host=os.getenv("DB_HOST", "localhost"),
            database=os.getenv("DB_NAME", "clustershift"),
            user=os.getenv("DB_USER", "postgres"),
            password=os.getenv("DB_PASSWORD", "postgres"),
            connect_timeout=3
        )
        conn.close()
        return jsonify({"database": "connected"}), 200

    except Exception as e:
        return jsonify({
            "database": "disconnected",
            "error": str(e)
        }), 503


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000)
