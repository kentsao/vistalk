# Vistalk content pipeline — for people who want to (re)build scenario packs
# on any machine. NOTE: this does NOT build the iOS/macOS app; that requires
# Xcode on macOS. Pair with an Ollama container (see docker-compose.yml).
FROM python:3.12-slim

WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY *.py ./

# Point at the sibling ollama service by default (see docker-compose.yml)
ENV OLLAMA_URL=http://ollama:11434
ENV VISTALK_MODEL=qwen3-vl:4b-instruct

ENTRYPOINT ["python"]
CMD ["gen_scenarios.py", "--help"]
