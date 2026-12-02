# SMART MIND — YouTube proxy

This is an independent Cloudflare Worker for the SMART MIND app. It keeps the Google YouTube Data API key on the server; never put that key in Flutter, GitHub source, app assets, or a --dart-define.

## Deploy

1. Create a Cloudflare account and install Wrangler locally.
2. From this directory, run `npx wrangler login`.
3. Create the server-side secret: `npx wrangler secret put YOUTUBE_API_KEY`.
4. Paste the YouTube Data API key when Wrangler prompts you.
5. Deploy: `npx wrangler deploy`.
6. Copy the Worker URL, for example `https://smart-mind-youtube-proxy.<your-subdomain>.workers.dev`.

The API key must have access to YouTube Data API v3. Do not share it in chat or commit it to this repository.

## Connect the Android build

Build the app with the Worker `/search` URL:

```bash
flutter build apk --release --dart-define=SMART_MIND_YOUTUBE_PROXY_URL=https://YOUR-WORKER.workers.dev/search
```

The app sends `GET /search?q=...&limit=...`. The Worker enforces strict SafeSearch and requests embeddable/syndicated videos. Results contain a video ID, title, description, and thumbnail; the app constructs the standard YouTube watch URL from the ID. This API does not expose a raw media-stream URL.

## Operational notes

- YouTube Data API quota applies. Search requests consume quota; avoid repeated searches and keep caching enabled.
- The Worker returns sanitized fields only; the API key is never returned.
- This is a discovery/watch-link integration, not in-app YouTube playback.
- Add Cloudflare rate limiting before public production launch.

The Flutter CI pipeline runs static analysis, unit tests, and a release APK build for this integration branch.
