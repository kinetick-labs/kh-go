# re2js Private Build Attribution

Source: re2js 1.3.3, Copyright (c) 2023 Alexey Vasiliev, MIT License. The build restores source from the original sourcemap of this pinned npm package; it does not modify the npm installation itself.

OHOS rg modifications: Unicode 16 shorthand/word classification; zero-width context and valid scalar determination at UTF-8 continuation positions. The modifications are expressed by adjacent minimal source diffs and UnicodeGroups.js; they only enter the OHOS rg private build and do not replace modules for other consumers.

The builder reads the full MIT text verbatim from the original package's LICENSE and preserves it along with modification notes in the generated artifact header. Artifacts are generated only in build/ and are not committed as source. See../README.md for the build entry point and rg scope notes.
