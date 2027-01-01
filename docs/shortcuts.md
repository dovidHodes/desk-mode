# Optional menu shortcuts

Desk Mode starts with one slider. To add named limits to the right-click menu, create a file called `modes.json` in `~/Library/Application Support/Desk Mode/`.

You can copy [the example](../modes.example.json) or start with these two shortcuts:

```json
[
  { "name": "Home", "limit": 55, "behavior": "drain" },
  { "name": "Trip", "limit": 100, "behavior": "full" }
]
```

Right-click the menu bar icon after saving. Choose a shortcut to apply it. The last active limit is stored by the service, separately from this file. The slider works with or without shortcuts.

| Field | What to enter |
| :--- | :--- |
| `name` | A unique name, up to 28 characters. |
| `limit` | A whole number from 20 to 99, or 100 for full charge. |
| `behavior` | `drain` to use battery power above the limit with the lid open, `hold` to stay on adapter power and let the level fall naturally, or `full` to hand charging back to macOS. |

Add up to eight shortcuts. Use lowercase behavior names. If your shortcuts disappear, check that the file is plain JSON with distinct names, then reopen the menu. Move the file out of the folder to hide the shortcuts.
