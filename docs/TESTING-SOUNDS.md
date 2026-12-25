# Sounds: test steps

Sync the Room in PowerShell, then Rojo > Connect in Studio and press Play:

    cd $HOME\Documents\high-rollers; git pull; rojo serve room.project.json --port 34873

1. Play one round of each table game. There is no "ding" anywhere.
   - **Dealer's Run:** a safe card is a soft rattle of chips. A risky card has a low heartbeat.
   - **Hands Off:** a pile you win alone is one low plucked string, a little higher for each pile.
   - **Meltdown:** a slice burning out is a short, quiet sizzle.
   - **Don't Get the Joker:** a pair is a card snap.
   - Leaving alone with the pot (Dealer's Run, Meltdown): chips and two low plucks.
2. Chips flying to a winner make a few soft ticks, not one for every chip.
3. Finish a drink: the glass is put down with a soft knock at the moment it lands. Buy a round: the
   table slam is heard as the drinks land.
4. Comment on a profile: three soft plucked notes.
5. Buy the Spotlight entrance: a quiet rush of air instead of the ding.

Every sound and its volume is in `src/shared/Config/Sound.luau`.
