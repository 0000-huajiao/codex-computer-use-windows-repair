# Codex Windows Computer Use Repair

This repo documents a practical repair path for a Codex Desktop for Windows issue where Chrome/Browser plugins appear installed, but Computer Use is unavailable and new threads show:

```js
nodeRepl.env.SKY_CUA_NATIVE_PIPE_DIRECTORY // undefined
nodeRepl.nativePipe                       // undefined
nodeRepl.nativePipe?.createConnection     // undefined
```

The core lesson: do not start by changing sandbox permissions. First verify plugin cache, marketplace pointers, `latest` pointers, and native runtime logs.

## Symptoms

- Chrome or Browser plugin appears present but cannot connect reliably.
- Computer Use bootstrap fails, often with an error like:

```text
Computer Use native pipe path is unavailable
```

- Codex Desktop logs may contain:

```text
Windows Computer Use helper paths are unavailable
computer-use native pipe startup failed
bundled_plugins_marketplace_resolve_failed
EPERM: operation not permitted, rename ... bundled-marketplaces ...
```

## What Was Broken

In the case this was built from, several layers were involved:

- The `openai-bundled` marketplace source pointed to a stale or incomplete temporary/WindowsApps path.
- `chrome/latest`, `browser/latest`, or `computer-use/latest` could be missing or stale.
- The plugin cache contained valid versioned plugin directories, but Codex Desktop could not consistently resolve them through the marketplace.
- Because Computer Use helper paths were unavailable, Codex Desktop did not inject `SKY_CUA_NATIVE_PIPE_DIRECTORY` or `nodeRepl.nativePipe` into new threads.

## Safe Repair Strategy

1. Back up Codex config and plugin cache.
2. Verify cached `browser`, `chrome`, and `computer-use` plugin directories are complete.
3. Recreate missing `latest` junctions.
4. Create a stable local `openai-bundled` marketplace under `Documents\Codex`.
5. Point `config.toml` at that stable marketplace.
6. Enable `browser@openai-bundled`, `chrome@openai-bundled`, and `computer-use@openai-bundled`.
7. Restart Codex Desktop and test in a new thread.

## Usage

Close Codex Desktop completely first, including the tray icon. Then run:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File ".\scripts\stabilize-openai-bundled-from-cache.ps1"
```

After the script completes, reopen Codex Desktop, create a new thread, and check:

```js
{
  SKY_CUA_NATIVE_PIPE_DIRECTORY: nodeRepl.env.SKY_CUA_NATIVE_PIPE_DIRECTORY,
  nativePipe: typeof nodeRepl.nativePipe,
  createConnection: typeof nodeRepl.nativePipe?.createConnection
}
```

If the repair worked, `nativePipe` and `createConnection` should no longer be `"undefined"`.

## Notes

- This script intentionally does not change `[windows] sandbox`.
- Only consider sandbox changes when logs show a clear elevation problem, such as `os error 740`.
- This script is designed for cases where complete versioned plugin caches already exist under:

```text
%USERPROFILE%\.codex\plugins\cache\openai-bundled
```

- If those caches are missing or incomplete, reinstalling or restoring official bundled plugins may be required before this script can help.

## Disclaimer

This is an unofficial community repair script. Review it before running, keep backups, and prefer official Codex updates or support guidance when available.
