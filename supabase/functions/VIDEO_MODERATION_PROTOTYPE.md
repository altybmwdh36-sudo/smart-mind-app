# SMART MIND video moderation prototype

This branch is isolated from production and from the protected reference build 474.

## Current implementation

- `moderate-video-metadata` accepts an authenticated POST request.
- It submits only the title and description to the OpenAI Moderation API.
- Flagged text is rejected automatically (`rejected`); no human-review queue is created.
- Clear text returns `text_clear`, **not** an approval to publish.
- Missing credentials, provider errors, malformed responses, and timeouts fail closed.
- The function never inserts into `video_submissions`, never changes storage, and never authorizes publication.

## Not implemented yet

This prototype does not inspect the video binary, sampled frames, soundtrack, speech, captions embedded in the picture, or comments. It is not yet connected to the Flutter publishing flow. Do not deploy it as a complete video moderation system and do not change the current publishing status logic based on this endpoint alone.

## Required next stages before any automatic publishing

1. Create a private/quarantined upload path with narrowly scoped authenticated upload permissions. Verify storage policies before changing them.
2. Run server-side media validation and malware/container checks.
3. Extract representative frames and run image moderation on those frames.
4. Extract audio and transcribe speech using an explicitly approved transcription provider or a tested self-hosted worker. Do not assume this is free.
5. Moderate the transcript and user-provided metadata.
6. Combine results: clear only when every required check completed; flagged results are rejected automatically (never sent to human review); uncertain results and any technical failure block publication without publishing.
7. Add a server-controlled state transition so clients cannot set `approved` directly.
8. Test owner, admin, member, banned-user, retry, timeout, duplicate-upload, and cleanup cases.
9. Benchmark latency and cost with representative safe test videos before promising speed or free operation.

## Security notes

- Keep `OPENAI_API_KEY` only in Supabase Edge Function secrets.
- Keep Edge Function JWT verification enabled and validate the caller's authenticated user and role before accepting upload-related actions.
- Never put Supabase service-role/secret keys in Flutter or GitHub.
- Do not expose quarantined media through a public bucket.
