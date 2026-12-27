# Development

Folders, modules and rules are in [ARCHITECTURE.md](ARCHITECTURE.md).

## Set up

```sh
brew install luacheck lefthook
lefthook install
ln -s "$PWD" "/Applications/World of Warcraft/_forever_/Interface/AddOns/OneButtonGold"
```

The game runs Lua 5.1. Homebrew no longer has it: build it from [lua.org](https://www.lua.org/ftp/lua-5.1.5.tar.gz) and put it on
your path as `lua5.1`.

## Check

```sh
lua5.1 tests/run.lua  # the tests, against a simulated game
lua5.1 tests/size.lua # the limit of lines
luacheck .            # lint
```

All three run before each commit and in CI.

- `/reload` in game loads your changes. Restart the game after adding or moving a file.
- BugSack and BugGrabber show the errors.
- A new game function must be added to `.luacheckrc`.

## Release

```sh
git tag -a v0.1.0 -m v0.1.0 && git push origin v0.1.0
```

This tests, packages and publishes a GitHub release. For CurseForge and Wago, add `X-Curse-Project-ID` and `X-Wago-ID` to
`OneButtonGold.toc`, and the secrets `CF_API_TOKEN` and `WAGO_API_TOKEN` to the repository.
