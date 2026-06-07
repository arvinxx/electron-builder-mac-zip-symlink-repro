# electron-builder macOS `zip` framework-symlink regression (26.15.0)

> Upstream issue: https://github.com/electron-userland/electron-builder/issues/9846

Minimal reproduction for an electron-builder regression introduced in **26.15.0**:
the macOS **`zip`** target no longer preserves the symlink farm inside `.framework`
bundles. After the zip is extracted (e.g. by **Squirrel.Mac during auto-update**, or
plain `ditto -x -k`), frameworks like `Electron Framework.framework` /
`Mantle.framework` end up with a real directory where `Versions/Current` should be a
symlink. `codesign` then rejects the whole app:

```
<App>.app: bundle format is ambiguous (could be app or framework)
In subcomponent: .../Contents/Frameworks/<Some>.framework
```

This is `errSecCSBadBundleFormat`, and it makes **`electron-updater` / Squirrel.Mac
auto-update fail at signature validation** — the update never installs.

- ✅ `26.14.0` and earlier: zip preserves symlinks, extracted app passes `codesign`.
- ❌ `26.15.0`: zip dereferences symlinks (and balloons in size), extracted app is ambiguous.
- ❌ `26.15.1`: **not fixed** (its only macOS-touching change is a lint/refactor).

## Run it

```bash
npm install
./repro.sh              # tests 26.14.0 (good) then 26.15.0 (bad)
# or: ./repro.sh 26.15.1
```

macOS only (uses `ditto` + `codesign`). The script builds the `zip` target unsigned
(`mac.identity: null`), extracts it, then ad-hoc deep-signs the result so the bundle's
structure is classified by `codesign` exactly as Squirrel.Mac would during update
validation. A real Developer ID certificate is **not** required to reproduce.

## Observed result

| | electron-builder 26.14.0 | electron-builder 26.15.0 |
|---|---|---|
| zip packer | `ditto` | `7zip` (downloads `7zip-darwin-arm64`) |
| zip size (same app) | ~113 MB | ~321 MB |
| `Versions/Current` after extract | symlink ✅ | real dir ❌ |
| `codesign` on extracted app | PASS | `bundle format is ambiguous` |

```
================= electron-builder@26.14.0 =================
zip size:   113M
Versions/Current is a symlink: yes ✅
>>> RESULT 26.14.0: PASS — valid, re-extractable bundle

================= electron-builder@26.15.0 =================
zip size:   321M
Versions/Current is a symlink: NO ❌ (framework structure broken)
EbZipRepro.app: bundle format is ambiguous (could be app or framework)
In subcomponent: .../Contents/Frameworks/Mantle.framework
>>> RESULT 26.15.0: FAIL — codesign rejected (ambiguous bundle)
```

## Suspected cause

The app-builder-bin Go→TS migration (#9829, shipped in 26.15.0) appears to have
switched the macOS `zip` packer to 7zip, which doesn't preserve `.framework`
`Versions/Current` symlinks the way `ditto` does. The ~2.8× zip size increase is
consistent with symlinked framework versions being dereferenced (content duplicated).

## Environment

- electron-builder 26.14.0 vs 26.15.0
- electron 41.3.0
- macOS arm64
