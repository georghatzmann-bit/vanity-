Fake Claude API data for `tests/Run-Tests.ps1` (group `claude`).

- `plan-ok.json` is the JSON text Claude would put into the `text` block of a successful
  structured-output response. It deliberately contains an unknown id, a risky id, a one-shot
  action, a tweak that is not applicable on Windows 11 and a duplicate, so the filter in
  `core/Claude.ps1` (`Select-VxClaudePlan`) is exercised. Only `gaming.gamedvr-off` and
  `gaming.mmcss-games` survive (plus `security.vbs-off` with `allowRisky`).
- The surrounding message envelopes (refusal, max_tokens, 401, 429, 400 mentioning
  `fallbacks`, 529) are built in the test itself and served by a local HttpListener mock
  (`VELOX_ANTHROPIC_BASE_URL`).
- `assistant-ok.json` (Presets & KI) is an answer of "Frag VELOX" (`core/Assistant.ps1`, schema
  `Get-VxAssistantSchema`): its tweak action holds an unknown, a risky, a one-shot id and two power
  plans of the same `exclusive` group; a page action points at an unknown target; the preset action
  uses the legacy id `ultimate`. `Select-VxAssistantActions` keeps `gaming.gamedvr-off`,
  `gaming.mmcss-games`, `power.ultimate-plan`, the Gaming-Lab page, the legacy preset (mapped) and the
  check, and adds the KI-Spiel-Tuner card for a question about one game. The fake CLI
  (`tests/fixtures/claude-cli/claude`) answers with it whenever the system text names "Frag VELOX".
