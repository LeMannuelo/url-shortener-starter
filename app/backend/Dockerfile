FROM python:3.11-slim

# Sin archivos .pyc y con logs sin búfer (aparecen al instante en Cloud Logging)
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PORT=8080

WORKDIR /app

# Primero las dependencias: si solo cambia el código, Docker reutiliza esta capa
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY . .

# No correr como root dentro del contenedor
RUN useradd --create-home appuser
USER appuser

# Cloud Run indica el puerto en $PORT; la forma "sh -c" permite expandir la variable
CMD ["sh", "-c", "exec uvicorn main:app --host 0.0.0.0 --port ${PORT}"]
