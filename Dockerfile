# etape1: build
FROM python:3.11-slim as builder

WORKDIR /app

COPY requirements.txt .

RUN pip install --break-system-packages --no-cache-dir -r requirements.txt

COPY . .

# etape2: Production
FROM python:3.11-slim
COPY --from=builder /app /app
WORKDIR /app

EXPOSE 8000

ENTRYPOINT ["python", "manage.py"]

CMD ["runserver", "0.0.0.0:8000"]
