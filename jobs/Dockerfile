FROM alpine:3.25.0

COPY crontab /etc/crontabs/root

CMD ["busybox", "crond", "-f", "-L", "/dev/stdout"]
