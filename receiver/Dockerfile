# Receiver without transcription:   docker build -t voice-receiver .
# With transcription (larger image): docker build --build-arg WHISPER=1 -t voice-receiver .
# Run:  docker run -d -p 127.0.0.1:8787:8787 -e RECEIVER_TOKEN=$(cat .token) \
#         -v voice-notes:/notes voice-receiver
# A named volume works as is. To use a host folder instead, make it writable
# by uid 65534 (nobody) first: sudo chown 65534 /path/to/notes
FROM python:3.12-slim
ARG WHISPER=0
RUN if [ "$WHISPER" = "1" ]; then pip install --no-cache-dir faster-whisper; fi
WORKDIR /app
COPY receiver.py .
ENV RECEIVER_DIR=/notes RECEIVER_PORT=8787 RECEIVER_HOST=0.0.0.0
# The volume is created from this folder, so it must belong to the user the
# receiver runs as, or every write fails with "Permission denied".
RUN mkdir -p /notes && chown nobody:nogroup /notes && chmod 700 /notes
VOLUME /notes
EXPOSE 8787
USER nobody
CMD ["python3", "receiver.py"]
