FROM php:8.2-fpm-alpine AS builder
WORKDIR /app
COPY --from=composer:2 /usr/bin/composer /usr/bin/composer
COPY composer.json composer.lock symfony.lock ./
RUN composer install --no-dev --no-scripts --no-autoloader --prefer-dist
COPY . .
RUN composer dump-autoload --optimize --classmap-authoritative && \
    php bin/console cache:clear --env=prod --no-debug

FROM php:8.2-fpm-alpine AS fpm
ENV APP_ENV=prod
WORKDIR /app
RUN apk add --no-cache fcgi && \
    adduser -D -u 1001 appuser
COPY --from=builder /app ./
RUN chown -R appuser:appuser /app/var
USER 1001
EXPOSE 9000
CMD ["php-fpm"]

FROM nginx:1.27-alpine AS runner
WORKDIR /app
COPY --from=builder /app/public ./public
COPY --from=builder /app/config ./config
RUN printf 'server {\n\
    listen 8000;\n\
    root /app/public;\n\
    location / {\n\
        try_files $uri /index.php$is_args$args;\n\
    }\n\
    location ~ ^/index\\.php(/|$) {\n\
        fastcgi_pass 127.0.0.1:9000;\n\
        fastcgi_split_path_info ^(.+\\.php)(/.*)$;\n\
        include fastcgi_params;\n\
        fastcgi_param SCRIPT_FILENAME $realpath_root$fastcgi_script_name;\n\
        fastcgi_param DOCUMENT_ROOT $realpath_root;\n\
        internal;\n\
    }\n\
    location ~ \\.php$ {\n\
        return 404;\n\
    }\n\
}\n' > /etc/nginx/conf.d/default.conf
EXPOSE 8000
USER nginx
CMD ["nginx", "-g", "daemon off;"]