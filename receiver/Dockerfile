# Receiver without transcription:   docker build -t voice-receiver .
# With transcription (larger image): docker build --build-arg WHISPER=1 -t voice-receiver .
FROM python:3.12-slim
ARG WHISPER=0
RUN if [ "$WHISPER" = "1" ]; then pip install --no-cache-dir faster-whisper; fi
WORKDIR /app
COPY receiver.py .
ENV RECEIVER_DIR=/notes RECEIVER_PORT=8787 RECEIVER_HOST=0.0.0.0
VOLUME /notes
EXPOSE 8787
USER nobody
CMD ["python3", "receiver.py"]
