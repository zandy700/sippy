# Contributing

Thanks for helping. Sippy is small and early, so focused changes are easiest to review.

## Build and test

You need macOS 13 or later and Swift 5.9 or later (Xcode or the Command Line Tools). There are no package dependencies.

```sh
bash tools/build_app.sh   # development app at .local/build/Sippy.app
bash tools/test.sh        # core checks; no Wine or network needed
```

To try real Windows programs in a development build, either use the in-app Wine download or run `python3 tools/fetch_sikarugir_runtime.py` (Python 3.12+). Development builds keep all bottles and logs in `.local/`, which Git ignores.

## Compatibility reports

These are very welcome. Use the **Compatibility report** issue template. Remove account names, emails and tokens from any logs you attach.

## Pull requests

- Run `bash tools/test.sh` before opening a pull request, and add a check in `Tests/CoreChecks` for new core behavior.
- Keep user-facing strings in both English and Simplified Chinese.
- Don't commit Wine builds, installers, bottles, logs or DMGs.
- Only contribute code you wrote or have the right to submit under the MIT License. Don't include code or assets taken from commercial products.
