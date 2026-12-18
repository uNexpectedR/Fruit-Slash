# Fruit Slash

Webcam fruit-slicing canvas game. Point with your index finger, or drag the mouse.

Endless: miss a fruit and you lose a life. Three lives ends the run. Bombs cost a life too.

## Play locally

Camera needs localhost (or HTTPS). Mouse works without a camera.

```
python3 -m http.server 8765 --bind 127.0.0.1
```

Open http://127.0.0.1:8765/

Files: `index.html`, `game.js`, `input.js`, `physics.js`
