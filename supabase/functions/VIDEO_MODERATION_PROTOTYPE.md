# SMART MIND text-only video metadata moderation prototype

This branch is isolated from production and from the protected reference build 474.

## Agreed scope for this stage

- Check only the submitted video title and description before publication.
- Do not inspect video frames, images, audio, speech, or soundtrack in this stage.
- A clear text result should proceed to direct publication without a human approval queue.
- A clear text result is not itself a publication authorization; the trusted server-side publishing flow must perform the state transition.
- Clearly flagged text is rejected automatically. It must not be sent to a "pending review" queue.
- If the moderation service is unavailable, times out, or returns an invalid result, do not publish. Return a retryable failure rather than a human-review status.
- After publication, members can report content. The owner/manager report dashboard handles those reports and any moderation action.

## Current implementation

- `moderate-video-metadata` accepts a POST request and checks only title and description with the OpenAI Moderation API.
- Flagged text returns `rejected`.
- Clear text returns `text_clear`, never `approved` or `publish_authorized=true`.
- Missing credentials, provider errors, malformed responses, and timeouts fail closed.
- The function does not insert into `video_submissions`, change storage, or authorize publication.
- This prototype is not yet connected to the Flutter publishing flow.

## Required before enabling direct publication

1. Implement a server-controlled publishing endpoint that validates the Supabase user session and membership/ban status.
2. The server must call this text moderation function (or share its trusted moderation logic) and set the publication state only after a clear result.
3. Ensure the client cannot set `approved` directly; enforce this through server-side checks and verified database permissions.
4. Keep the existing upload provider and video playback/fetch/broadcast paths unchanged.
5. Add automated tests for member, owner/admin, banned user, flagged text, provider failure, retry, duplicate submission, and unauthorized direct status updates.
6. Keep the post-publication report path available for owner/manager action.

## Explicitly deferred

Video-frame/image moderation, audio extraction, speech transcription, and any additional paid media-analysis service are deferred. Text-only moderation cannot detect material inside the video itself; member reports remain important but are not a substitute for visual/audio screening.

## Security notes

- Keep `OPENAI_API_KEY` only in Supabase Edge Function secrets.
- Keep Edge Function JWT verification enabled and validate the caller's actual user identity server-side.
- Never put Supabase service-role/secret keys in Flutter or GitHub.
- Do not change production database or storage policies from this prototype.
