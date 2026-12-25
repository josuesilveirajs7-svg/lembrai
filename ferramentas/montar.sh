#!/bin/sh
# Compila o app e deixa em publicar/public, que é o que a Vercel serve.
set -e
cd "$(dirname "$0")/.."
flutter build web --release --no-web-resources-cdn
rm -rf publicar/public
cp -r build/web publicar/public
cd publicar/public
find . -name '*.symbols' -delete
rm -rf canvaskit/skwasm* canvaskit/wimp* canvaskit/webparagraph flutter_service_worker.js
