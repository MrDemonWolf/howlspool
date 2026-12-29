# Twitch prints

HowlSpool listens for Twitch events on the Mac. You can design and test a ticket before connecting an account.

**29 December 2026.** MrDemonWolf, Inc. registered HowlSpool as a **Public** client in **Application Integration**. The signed local ZIP contains the registered ID. The Mac app showed **Connect with Twitch** without a developer setup field. Twitch accepted a device-code request for the three read scopes below. Broadcaster consent, token refresh and live events still need an account test.

## Pick a layout and test it

1. Open **Twitch Prints → Ticket** and choose an **Event**. Select **Classic**, **Compact** or **Headline** under **Ticket layout**.
2. Add an optional headline and footer. Save a Note or another non-custom template to make **Saved style** available. It reuses typefaces, artwork, darkness and padding. The ticket supplies its own text, size and alignment. The sample updates as you edit.
3. Choose **Review Test Print** or press **Command-P** to see a sample without a Twitch account or printer. To send it, select a printer and choose **Print One Copy**. If the ticket is too tall, try Compact or reduce padding.
4. Enable only the events you want to receive. Use a reward ID for a specific reward, a minimum count for Bits, gifts or raids, and viewer-name or message controls where available.
5. When Twitch is listening, open **Approvals** and use **Review** or **Reject** for each waiting ticket. **Stop Twitch** clears the waiting list and stops intake. Closing the window or putting the Mac to sleep stops the listener.

![Offline Twitch Prints editor showing a sample Channel Points ticket with the Classic layout and viewer details turned off](../assets/ui-twitch.png)

## Connect an account

1. Open **Twitch Prints → Connection** and choose **Connect with Twitch**. If **Developer Setup** appears and sign-in is disabled, enter the public Client ID there first.
2. Choose **Copy Code** and **Open twitch.tv/activate**. Confirm the code and approve your broadcaster account in the browser. You can cancel while HowlSpool waits, or request a new code after the old one expires.
3. After sign-in, enable the events you want in **Ticket**. Return to **Connection** and choose **Start Listening**. **Stop Listening** clears pending approvals and keeps your sign-in for next time. [App registration](https://dev.twitch.tv/docs/authentication/register-app/) · [Twitch device-code flow](https://dev.twitch.tv/docs/authentication/getting-tokens-oauth/#device-code-grant-flow)

**Unlink** removes credentials from this Mac. To withdraw the grant on Twitch, use **Manage Twitch Connections** and disconnect the application in [Twitch settings](https://www.twitch.tv/settings/connections). The local duplicate history is separate. [Release checklist](distribution.md#twitch-and-physical-prints)

### Bundle the public Client ID

1. Open **Applications → HowlSpool → Manage** in the [Twitch Developer Console](https://dev.twitch.tv/console/apps). Use the existing public Client ID. The registered redirect is `http://localhost`. The [device-code flow](https://dev.twitch.tv/docs/authentication/getting-tokens-oauth/#device-code-grant-flow) uses Twitch’s activation page and requires no local server or client secret. Keep tokens out of build configuration.
2. From the repo root, copy the example and set `HOWLSPOOL_TWITCH_CLIENT_ID` in the ignored `Config.xcconfig` file. Do this once per checkout.

   ```bash
   cp -n apps/native/HowlSpool/Config.xcconfig.example apps/native/HowlSpool/Config.xcconfig
   ```

3. Run `./script/build_and_run.sh package`. The ZIP at `DerivedData/HowlSpool-Local.zip` includes the ID. Recipients can go directly to **Connect with Twitch** and approve access to their own account in the browser.

Private GitHub QA builds require the public Client ID in the repository variable `HOWLSPOOL_TWITCH_CLIENT_ID`. Main and manual runs stop before packaging if the value is missing, malformed or differs from the bundled ID. Pull request builds leave the ID blank and use the manual field. [GitHub Actions variables](https://docs.github.com/en/actions/how-tos/write-workflows/choose-what-workflows-do/use-variables)

## Event map

Use the broadcaster's user ID as `broadcaster_user_id` except for raids. Account sign-in requests the three read scopes below so it can happen before choosing rules. Starting the listener subscribes only to enabled rules. Versions below are strings in subscription requests. See Twitch's [Channel Points](https://dev.twitch.tv/docs/eventsub/reference/channel-points), [channel events](https://dev.twitch.tv/docs/eventsub/reference/channel) and [current scopes](https://dev.twitch.tv/docs/authentication/scopes/).

| Rule | EventSub type | Version | Required scope for this design |
| --- | --- | --- | --- |
| Custom reward | `channel.channel_points_custom_reward_redemption.add` | 1 | `channel:read:redemptions` |
| Reward status changes | `channel.channel_points_custom_reward_redemption.update` | 1 | `channel:read:redemptions` |
| Automatic reward | `channel.channel_points_automatic_reward_redemption.add` | 2 | `channel:read:redemptions` |
| Bits used | `channel.bits.use` | 1 | `bits:read` |
| Cheers only, alternative | `channel.cheer` | 1 | `bits:read` |
| New subscription | `channel.subscribe` | 1 | `channel:read:subscriptions` |
| Gift batch | `channel.subscription.gift` | 1 | `channel:read:subscriptions` |
| Shared resubscription | `channel.subscription.message` | 1 | `channel:read:subscriptions` |
| Incoming raid | `channel.raid` | 1 | No additional scope. WebSockets still require a user token. |

### Choose one print per action

- **Rewards.** Filter custom events by optional `reward_id` for one rule, or allowlist IDs locally. Key by redemption ID. Include already-fulfilled adds for rewards that skip Twitch's queue. Updates cancel waiting jobs or change their status without creating another print. Retain a short cancellation record for out-of-order delivery. Automatic v2 uses its own reward types. `channel:manage:redemptions` is an alternative for these subscriptions, but exceeds read-only needs. [Only the creating app can update unfulfilled redemptions](https://dev.twitch.tv/docs/api/reference/channel-points). Rejecting a print locally does not refund points.
- **Bits.** Prefer `channel.bits.use` with allowlisted subtypes, initially `cheer`. This event covers Bits spent on power-ups, which automatic reward v2 excludes. Extension transactions are excluded. For a dedicated Cheers rule, `channel.cheer` is an alternative with anonymous-event fields. Never enable both for the same activity. HowlSpool ignores power-ups and unknown subtypes.
- **Subscriptions.** Ignore `is_gift=true` on `channel.subscribe`. Print one aggregate ticket from `channel.subscription.gift` using `total`, never one per recipient. Respect anonymous or missing identities. A shared resub can have empty text. Keep it distinct from a new sub and suppress or review overlapping new-sub/resub notices for the same viewer. Automatic recurring renewals are not a reliable print event.
- **Raids.** Set only `to_broadcaster_user_id` for incoming raids. Include the viewer count on one ticket. The source channel appears when **Show viewer name** is on. Never multiply copies by viewers, Bits, months or gifts.

## Authentication and delivery

**Local path.** HowlSpool verifies the Twitch activation link and polls until approval, expiry or cancellation. Sign-in requires outgoing network access. Starting the listener rechecks the saved grant against the enabled rules.

Store tokens in Keychain, isolated from tests. [Validate](https://dev.twitch.tv/docs/authentication/validate-tokens/) at startup and hourly. Match client, broadcaster and scopes. [Refresh](https://dev.twitch.tv/docs/authentication/refresh-tokens/) serially on expiry or 401, save rotated tokens, retry the API call once and request sign-in if invalid. Stop on revocation, invalidate pending approvals and clear credentials on unlink. Never log tokens, device codes or raw viewer payloads.

**Account check.** Twitch documents refreshing a public-client token without a client secret. Verify consent, refresh and reconnection with the registered public client before relying on a long stream. If refresh fails, the app pauses intake until the broadcaster signs in again. [Refreshing Twitch tokens](https://dev.twitch.tv/docs/authentication/refresh-tokens/)

| Lifecycle | Local WebSocket | Hosted webhook, deferred |
| --- | --- | --- |
| Start | Open `wss://eventsub.wss.twitch.tv/ws`. After `session_welcome`, POST to `/helix/eventsub/subscriptions` with user Bearer token, matching Client-Id and session ID. Create the first subscription within the default 10 seconds. | Requires a public HTTPS callback on port 443, server-held secrets and an app token after any required broadcaster grants. Verify the signed challenge, return its exact text as plain text. |
| Healthy | Receive notifications and keepalives. Answer protocol Ping with Pong. Never send app heartbeat or subscription JSON on the socket. Reset the inactivity timer on notifications or keepalives only. | Before processing, verify HMAC-SHA256 over message ID + timestamp + raw body using the webhook secret and constant-time comparison. Check freshness and deduplicate. Accept valid messages promptly with 2xx, process later. |
| Interrupted | On `session_reconnect`, immediately use Twitch's unchanged reconnect URL. Keep the old socket until the new welcome, then close it within the 30-second grace period. Subscriptions transfer. For an actual loss or missing keepalive, reconnect with capped jittered backoff and recreate subscriptions. | Retries can duplicate deliveries. Repeated failures risk revocation. Handle revocations, alert the user and reconcile subscriptions. Requires secure retention and authenticated delivery to a local Mac. |
| Closed or asleep | Quit stops intake. Sleep or lost network can create gaps with no replay. Show when listening stopped. Closing the last window should disarm unless a visible background mode is explicitly chosen later. | A live server can receive events with the app closed. Paper still requires an awake connected host. Do not flush old alerts to the printer on wake. |

Twitch documents [transport and token requirements](https://dev.twitch.tv/docs/api/reference/eventsub), [WebSocket lifecycle](https://dev.twitch.tv/docs/eventsub/handling-websocket-events/), [webhook verification](https://dev.twitch.tv/docs/eventsub/handling-webhook-events/) and [subscription costs](https://dev.twitch.tv/docs/eventsub/manage-subscriptions/). HowlSpool surfaces subscription conflicts and rate limits with instructions and stops on revocation. The local option keeps event data on the broadcaster's Mac and avoids new infrastructure.

## Paper and privacy limits

Review [Twitch's distribution constraints](distribution.md#twitch-and-physical-prints) before a public release. Keep the paper with the broadcaster. Avoid offering physical rewards for Bits or points, and use synthetic events for testing. Do not assume a viewer's message can become a permanent printed record.

These limits apply to live Twitch intake. The manual sample preview remains available when intake is off.

1. **Off by default.** Enable events individually and connect for each session. Choose a layout and a reward ID or threshold where available. Every live ticket requires review. Automatic printing is a future capability.
2. **Reject stale or repeated messages.** Follow [Twitch replay guidance](https://dev.twitch.tv/docs/eventsub/). Reject timestamps over ten minutes old, malformed or implausibly ahead. Keep a bounded local 15-minute record of processed message IDs and applicable event IDs across reconnects and restarts. Record acceptance before dispatch. If a limit or persistence failure prevents safe deduplication, pause. Never replay an interrupted print automatically.
3. **Bound the queue.** One job active, five waiting, one copy each. Start at three Twitch prints per rolling minute and fifteen per hour, 30 seconds per rule and 60 seconds per viewer. Use a shared bucket for anonymous events. Cap each at 320 rows including feed (about 41 mm at nominal pitch). Expire pending approvals after two minutes. Enforce limits at intake and dispatch. Summarize or discard excess on screen without automatic catch-up.
4. **Treat every name and message as untrusted.** Bound input bytes before parsing, normalize Unicode, remove unsafe controls and direction overrides, collapse whitespace and limit viewer messages to 80 grapheme clusters. The short raster limit still applies. Text stays literal and never loads remote images or URLs. Hide viewer names and messages by default.
5. **Keep control on the Mac.** Preview the exact frozen raster. Approve, reject, pause, clear and stop must remain accessible. **Stop Listening** clears waiting Twitch jobs and stops intake. Use **Stop Sending** in the printer status bar to interrupt an active print. Already-buffered paper may still move. Disconnects, heat warnings, unknown state or a changed printer disarm automatic output. Require fresh review after recovery.

[Mock and account checks](plan.md) precede any live print. A webhook would require a separate decision about offline intake, hosting, privacy, retention and cost.
