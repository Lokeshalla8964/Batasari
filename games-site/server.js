const path = require('path');
const http = require('http');
const express = require('express');
const { Server } = require('socket.io');
const { mountGame } = require('./lib/rooms');

// Every game on the site. To add one: write games/<id>/rules.js, put its page
// in public/<id>/, and list it here.
const GAMES = [require('./games/cricket/rules')];

function createServer() {
  const app = express();
  app.disable('x-powered-by');
  app.use(express.static(path.join(__dirname, 'public')));
  // 3D engine, served from our own server so pages never wait on another site.
  app.use('/vendor/three', express.static(path.join(__dirname, 'node_modules/three/build'), { maxAge: '7d' }));
  app.get('/health', (_req, res) => res.json({ ok: true }));
  app.get('/api/games', (_req, res) => {
    res.json(GAMES.map(({ id, title, blurb, players }) => ({ id, title, blurb, players, url: `/${id}/` })));
  });
  // Fixed data a game's page needs once (player lists, choices), not on every update.
  for (const g of GAMES) {
    if (g.data) app.get(`/api/games/${g.id}/data`, (_req, res) => res.json(g.data));
  }

  const server = http.createServer(app);
  const io = new Server(server, { cors: { origin: false } });
  const mounted = Object.fromEntries(GAMES.map((g) => [g.id, mountGame(io, g)]));

  return { app, server, io, games: mounted };
}

if (require.main === module) {
  const port = Number(process.env.PORT) || 3000;
  createServer().server.listen(port, () => console.log(`Games site running on http://localhost:${port}`));
}

module.exports = { createServer };
