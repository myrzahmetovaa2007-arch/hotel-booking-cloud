FROM nginxinc/nginx-unprivileged:1.27-alpine
COPY templates /etc/nginx/templates
COPY html /usr/share/nginx/html
ENV HOTEL_UPSTREAM=http://hotel-service:80 BOOKING_UPSTREAM=http://booking-service:80 REVIEW_UPSTREAM=http://review-service:80
EXPOSE 8080
