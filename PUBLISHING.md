# Publishing this as a Railway template

Services, volumes and variables live in Railway's template composer and cannot be
committed, so this is done once in the UI.

1. Push to `main`. The *Image* workflow tests and publishes
   `ghcr.io/kolebjak/railway-vroom`. Make that package **public** in its GitHub
   package settings, or Railway cannot pull it.
2. [railway.com/templates](https://railway.com/templates) → **New Template**, named
   `VROOM + Valhalla`.
3. Add service `valhalla` (the name matters) from the image
   `ghcr.io/kolebjak/railway-valhalla:latest`:
   - Volume at `/custom_files`.
   - No healthcheck path: the first tile build outlasts any window.
   - Variables:

     ```
     tile_urls=https://download.openstreetmap.fr/extracts/europe/monaco-latest.osm.pbf
     server_threads=1
     VALHALLA_MAX_LOCATIONS=500
     VALHALLA_MAX_MATRIX_PAIRS=250000
     ```
4. Add service `vroom` from the image `ghcr.io/kolebjak/railway-vroom:latest`:
   - Healthcheck path `/health`. It runs a tiny solve and does not need Valhalla.
   - No volume.
   - Variables: paste `.env.example` into the *Raw Editor*.

   Keep `VALHALLA_PORT=8002` literal. `${{valhalla.PORT}}` resolves to nothing unless
   `PORT` is set by hand on that service, because Railway only injects it at runtime.
5. Leave public networking off for `valhalla`. Turn it on for `vroom` (port 3000) only
   if you accept an unauthenticated solver on the internet.
6. Deploy it once from the composer, run the README's `curl`, then publish and add the
   deploy button to `README.md`.
