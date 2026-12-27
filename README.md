# Next Gold

World of Warcraft: Forever addon. One plan and one button: buy, craft and post in batches.

Requires [Auctionator](https://www.curseforge.com/wow/addons/auctionator). Optional:

- Questie, with QuestieDB: the way to vendors, mailboxes and auctioneers, and recipes worth learning
- TomTom: its arrow leads to the next stop
- TradeSkillMaster, with its desktop app: how well goods sell in your region

Open it in game with `/gold`.

## Development

```sh
brew install luacheck lefthook
lefthook install
ln -s "$PWD" "/Applications/World of Warcraft/_forever_/Interface/AddOns/NextGold"
```

- The game runs Lua 5.1. Homebrew no longer has it: build it from [lua.org](https://www.lua.org/ftp/lua-5.1.5.tar.gz) and put it
  on your path as `lua5.1`.
- `lua5.1 tests/run.lua` runs the tests against a simulated game, `lua5.1 tests/size.lua` checks the limit of lines, and `luacheck .`
  lints. All three run before each commit and in CI.
- `/reload` in game loads your changes. Restart the game after adding or moving a file. BugSack and BugGrabber show the errors.
- A new game function must be added to `.luacheckrc`.
- Folders, modules and rules: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Release

```sh
git tag -a v0.1.0 -m v0.1.0 && git push origin v0.1.0
```

This tests, packages and publishes a GitHub release. For CurseForge and Wago, add `X-Curse-Project-ID` and `X-Wago-ID` to
`NextGold.toc`, and the secrets `CF_API_TOKEN` and `WAGO_API_TOKEN` to the repository.

## License

All rights reserved. You may install and use the addon, but not reuse its code. See [LICENSE](LICENSE).
