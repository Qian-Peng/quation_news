# BlockBeats integration
User authorized integration and supplied BLOCKBEATS_API_KEY in local zsh environment.

- Add blockbeats / blockbeats_important subscriptions; keep existing selections. Use official API /v1/newsflash, type=important for important feed.
- Keychain storage; explicit environment import CLI in signed app, no secrets in arguments, repository or logs. Settings SecureField for future replacement.
- Independent polling worker (default 300 sec, settings 60/180/300/900/1800). No claimed quota; 429/auth/application errors shown with bounded backoff, never block Equation requests.
- Namespaced IDs prevent source collisions. User correction: keep BlockBeats all/important feeds separate; suppress only re-poll notifications within the same subscription. First subscription silent.
- Adapter converts local UTC+8 create_time to UTC and HTML body to plain text. No inferred coin tags: for BlockBeats coin filter matches ticker tokens in title/body; label this behavior.
- Resumable page catchup with 3 pages per turn; response generation guards subscription/credential changes.
- Tests: ID collisions, separate subscription rows, auth error inside HTTP200, dates, HTML, independent importance and stable equal-time ordering, pagination termination, source-specific filtering. Build/performance tests, UI validation, independent review, sync repository.
