# Play with Friends

A games website where friends play together online in private rooms. The
first game is **Cricket**: a 3D match in the browser where friends draft India
cricketers into two teams, then bowl and bat against each other live.

Nothing to install for players: open the link, type a name, share the room code.

## Cricket

- **Two ways to play** (the host chooses in the room):
  - **Captains & draft**: each side drafts a team, and its captain controls
    everyone in it. Friends on the same side take an over each. A side with
    nobody on it is played by the computer, so one person can play the computer.
  - **One cricketer each**: every friend picks one cricketer and plays only
    them: bat when they are in, bowl their overs.
- **Bowling**: choose the line (leg, stumps, off) and the delivery. Pace bowlers
  have a quick ball, slower ball, yorker and bouncer. Spinners have a stock ball,
  flighted ball, quicker one and wrong'un.
- **Batting**: Defend, Drive or Loft, and tap just as the ball reaches the bat.
  Early sends it to the leg side, late to the off side, and badly timed shots get
  you out.
- A TV camera behind the bowler, fielders who run and take catches, flying
  stumps, ball-by-ball commentary, a live scoreboard and a full scorecard.
- Left-handed batters and left-arm bowlers play the right way round: the field
  and the camera flip for them, as on TV.
- Settings: 1 to 20 overs, 2 to 11 players a side, and the time to choose.

The players are India cricketers, past and present (`games/cricket/roster.js`).
The game uses their names only, with no photos or team logos. The batting and
bowling numbers are rough game ratings for fun, not official figures. Edit them
in that file.

## Run it on your computer

Needs Node.js 18 or newer.

```bash
cd games-site
npm install
npm start          # http://localhost:3000
npm test           # rules and online tests
```

To try a room with friends on the same Wi-Fi, open `http://<your-computer's-IP>:3000`
on their phones.

## Put it online (Render)

The site needs a server that keeps WebSocket connections open, so host it on
Render rather than Vercel. The free plan is enough.

1. Push this repository to GitHub.
2. On [render.com](https://render.com), sign in with GitHub and choose
   **New > Blueprint**.
3. Pick this repository. Render reads `render.yaml` at the top of the repository
   and creates a web service called `play-with-friends` from the `games-site` folder.
4. Press **Apply**. After the build, the site is live at
   `https://play-with-friends.onrender.com` (or a similar name). Share that link.

Without the Blueprint: **New > Web Service**, choose the repository, and set
Root Directory `games-site`, Build Command `npm ci --omit=dev`, Start Command
`node server.js`, Health Check Path `/health`.

On the free plan, the service sleeps after 15 minutes with no visitors, and the
first visit after that takes about a minute to wake it. Rooms live in the
server's memory, so a restart or sleep closes any open rooms.

## How it is built

- `server.js`: Express for the pages, Socket.IO for the live rooms. Each game
  gets its own namespace, `/<game id>`.
- `lib/rooms.js`: private rooms for any game. It handles 5-letter room codes,
  reconnecting to the same seat after a dropped connection, passing on the host
  role, timers and removing old rooms.
- `games/cricket/`: the cricket rules (`rules.js`) and the players (`roster.js`).
  The server decides every ball, so nobody can cheat from their browser.
- `public/cricket/`: the page (`app.js`) and the 3D ground (`scene.js`, using
  Three.js). Every device plays the same delivery from the same moment, and the
  batter's tap is timed on their own device, so the game is fair on any network.
- `public/shared/`: the room connection, sound effects and the site's look.

## Adding another game

1. Make `games/<id>/rules.js` exporting
   `{ id, title, blurb, players, createRoom, addPlayer, publicState, actions }`.
   Optionally add `data`, `deadline` and `onDeadline`. `games/cricket/rules.js`
   shows the full shape.
2. Add it to the `GAMES` list in `server.js`.
3. Make its page in `public/<id>/`, using `public/shared/room.js` to connect.

The home page lists every game in `GAMES` automatically.
