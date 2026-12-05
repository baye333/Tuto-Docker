# etape1: build
FROM python:3.11-slim as builder

WORKDIR /app

RUN python -m venv /opt/venv

ENV PATH="/opt/venv/bin:$PATH"

COPY requirements.txt .

RUN pip install --no-cache-dir -r requirements.txt

COPY . .

# etape2: Production
FROM python:3.11-slim
COPY --from=builder /opt/venv /opt/venv

COPY --from=builder /app /app

ENV PATH="/opt/venv/bin:$PATH"
EXPOSE 8000

ENTRYPOINT ["python", "manage.py"]

CMD ["runserver", "0.0.0.0:8000"]
