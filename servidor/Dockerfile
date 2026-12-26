FROM python:3.13-slim
WORKDIR /app
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 RAIZ=/app
COPY servidor/requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY datos datos
COPY fotos fotos
COPY servidor/travel travel
RUN useradd --system travel
USER travel
EXPOSE 8000
HEALTHCHECK --interval=10s --timeout=4s --start-period=20s \
  CMD python -c "import urllib.request as u; u.urlopen('http://127.0.0.1:8000/salud', timeout=3)"
# Un solo proceso: los topes de uso viven en memoria.
CMD ["uvicorn", "travel.app:app", "--host", "0.0.0.0", "--port", "8000", "--proxy-headers"]
