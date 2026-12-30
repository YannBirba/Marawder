FROM python:3.13-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY marawder_vision.py blur.py LICENSE ./
COPY models models
USER nobody
EXPOSE 8900
HEALTHCHECK --interval=30s --timeout=5s CMD ["python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8900/health', timeout=4)"]
CMD ["python", "marawder_vision.py"]
