# SMART MIND free text-only video screening

This isolated draft does not modify protected reference build 474, production database policies, storage settings, Google fetching, playback, reels, or broadcast paths.

## Agreed scope

- Free local keyword screening of the video title and description only; no external moderation API is called.
- Matching a configured blocked word/phrase rejects the upload automatically, without a human-review queue.
- A text that does not match the starter list can publish directly through the server endpoint.
- Members can report published videos; owner/manager reviews reports and takes action.
- Image, frame, audio, and speech screening are deferred.

## Limitations

This is a simple word/phrase filter, not AI understanding. It can miss altered spellings, coded language, and harmful meaning without blocked words. It can also reject harmless text if the starter list is too broad. The blocked-term list must be reviewed and tuned by the owner. It does not guarantee that every published video is appropriate because the video content itself is not inspected.

## Server-side publishing

The Flutter publish screen calls the trusted endpoint. The endpoint validates the Supabase session, checks account/membership/ban status, verifies the uploaded object belongs to the caller, checks title and description against the local list, then creates the approved record only if the text passes.

## Activation blockers

1. Production RLS policy `members publish videos directly` currently permits direct client inserts with `status='approved'`. It must be changed to prevent bypassing the server endpoint. This draft has not changed that policy.
2. The `smart-mind-videos` bucket is public. A newly uploaded object may be reachable by its public URL before the text check finishes. Making it private requires coordinated playback URL changes and is not included.

## Before activation

Run Deno checks, Flutter analysis/tests, and authenticated integration tests. Then review and explicitly approve the required RLS policy change and deployment. No Edge Function deployment or production policy/storage changes are made by this draft.
