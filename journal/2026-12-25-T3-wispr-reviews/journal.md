# T3 Wispr Flow reviews, App Store notes, teardowns

## Did
- A subagent fetched the App Store iTunes lookup API and the customer-reviews RSS feed, `wisprflow.ai/whats-new`,
  TechCrunch, 9to5Mac, Hacker News and a macOS teardown with curl.
- I re-fetched the iTunes lookup, the teardown and the whats-new page myself and confirmed: version 2.1.1, 22,527
  ratings at 4.85, 255 MB, iOS 18.3+, Baseten gRPC host, PostHog/Sentry/Segment/Datadog, accessibility-tree text
  sent, Continuous Dictation off by default, orange failed transcripts with Retry.
- Added the part to `docs/research/prior-art.md` section 7 (reviews, changelog, press, teardown, lessons), fixed the
  Start-latency sentence and the section 7 heading.

## Tried that failed
- Reddit: 403 and redirects.
- DuckDuckGo, Brave, Mojeek: blocked or rate-limited. Bing ignored the search terms.
- No WebSearch tool here: curl only.
- Headless chromium (`agent-runner shot`): Reddit search shows "You've been blocked by network security"; Product
  Hunt reviews stay on a Cloudflare "Performing security verification" page. Both need a person's browser.

## Not verified
- Reddit threads, Product Hunt, YouTube and MacStories were not searched (blocked).
- NYT 2026-08-19 piece presumed paywalled, not tried.
- Free tier of 500-550 words/week comes from reviews only; the pricing page says "Limited words per week".
- Review quotes come from the App Store RSS feed via the subagent. I spot-checked the metadata, not every quote.
- No iOS teardown exists: the teardown is of the macOS app, and the iOS app may differ.
- The 2.0.4 move to in-keyboard recording is inferred from reviews, not stated by Wispr.
- No device test.
