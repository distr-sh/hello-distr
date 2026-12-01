# hello-distr backend

This is the Python backend server of `hello-distr`.
It connects to the postgres database and offers the following API endpoints:

* `GET /health`
* `GET /latest-message`
* `POST /messages`

Dependencies are managed with [uv](https://docs.astral.sh/uv/) in [`pyproject.toml`](pyproject.toml)
and locked in [`uv.lock`](uv.lock).

## Local development

Make sure to have a postgres instance running, e.g. by starting the one given in the [root docker compose file](../docker-compose.yaml):

```shell
mise run dev:db
```

To install the dependencies and run the application locally:

```shell
mise run dev:backend
```

The server will be available at [http://127.0.0.1:5000](http://127.0.0.1:5000).

To lint, format and test the backend:

```shell
mise run lint:backend
mise run format:backend
mise run test:backend
```

To add or update a dependency, use `uv add <package>==<version>` (or edit `pyproject.toml` and run `uv lock`).

**Create a message**

```shell
curl -X POST http://127.0.0.1:5000/messages -d '{"text": "hello distr 1"}'  -H 'Content-Type: application/json'
```

**Read the latest message**

```shell
curl http://127.0.0.1:5000/latest-message
```
