# Provisional packaging (D12)

Run `make package-preview` with Godot 4.7.2, Python 3, Git, GNU Make, unzip and sha256sum. The command archives tracked HEAD files under addons/action5 plus LICENSE, writes a commit-specific ZIP, SHA256SUMS and a JSON file inventory in build/packages, and runs the existing isolated gameplay fixture against the extracted archive. Uncommitted source changes are intentionally not included. The fixture remains outside the archive.

The Package Preview workflow uploads only CI artifacts, never a GitHub release. The current directory selection is provisional, not an approved distribution manifest or public API contract.

## Release gate

After LEVEL-07 and D11 acceptance, review the package inventory and attribution, complete extension recipes and external-project combat/model tests, and validate native and WebGL2 exports from the exact archive. Require tagged master Checks and Full E2E, matching artifact hashes, owner acceptance and explicit release approval. Only then enable publication of the validated artifacts (without rebuilding them). Windows/macOS and browser compatibility claims require actual evidence. No tag or publishing trigger is enabled by this preparation.

Existing demo exports remain in the main CI workflow; they are not proof of packaged-project export acceptance.
