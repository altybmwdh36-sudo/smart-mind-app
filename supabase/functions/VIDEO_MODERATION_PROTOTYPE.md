# SMART MIND text-only video metadata moderation

This work is isolated in a draft pull request and does not modify the protected reference build 474 or production database policies.

## Agreed scope

- Check only the submitted video title and description before publication.
- Clearly flagged text is rejected automatically, without a human-review queue.
- A service error, timeout, or malformed response blocks publication and permits retry; it is never converted to an approval or a pending-review state.
- Clear metadata is eligible for direct publication through the trusted server endpoint.
- After publication, members can submit reports for owner/manager action.
- Video frames, images, audio, and speech analysis are deferred.

## Code added

- `moderate-video-metadata`: isolated metadata moderation prototype.
- `publish-video-after-text-check`: server-side publishing endpoint. It validates the caller's Supabase session, checks profile/membership/ban status, verifies that the uploaded object belongs to the caller, checks title/description, rejects flagged text, and creates the approved row only after a clear moderation result.
- Flutter's publish screen now calls the server endpoint instead of inserting `status=approved` directly. A text-flagged response is returned to the app as a normal decision so it can show the automatic rejection message.

## Critical activation blocker

The current production RLS policy named `members publish videos directly` still allows authenticated users to insert their own `video_submissions` row with `status='approved'`. This means a modified client could bypass the new endpoint until that INSERT policy is removed or replaced with a policy that denies direct client inserts. No database policy has been changed by this draft.

The `smart-mind-videos` bucket is currently public. The existing video URL and playback path are intentionally unchanged in this draft; this means a newly uploaded object can be fetched by anyone who obtains its public URL before the text check completes. A private quarantine bucket would close that exposure, but would require a coordinated playback/URL change and is not included here.

## Before activation

1. Review and approve the database INSERT-policy change.
2. Decide separately whether to keep the existing public bucket behavior or approve a private quarantine design with matching playback changes.
3. Run CI, Flutter analysis/tests, and authenticated integration tests.
4. Deploy the Edge Function only after the above checks and explicit production approval.

## Security

- `OPENAI_API_KEY` stays in Supabase Edge Function Secrets.
- Supabase secret/service-role keys are read only inside the Edge Function and are never sent to Flutter.
- Do not change Google fetching, video playback, reels, or broadcast paths in this work.
