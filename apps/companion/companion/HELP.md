## myPresenter

Change slides and screens in myPresenter from your Stream Deck or another control surface. You need myPresenter 0.4.26 or later.

### Connect

1. On the myPresenter computer, open **Settings**.
2. Select **More connections**.
3. Select **Local API**.
4. If Companion is on another computer, enable **Allow local network**.
5. In Companion, type the address of the myPresenter computer. If both programs are on one computer, use `127.0.0.1`.
6. If Companion is on another computer, copy the token from myPresenter to the field **Token**.

The connection becomes green. If the connection stops, the module tries again every two seconds. A button that you press during that time does nothing, also not later.

### Ready buttons

Drag a button from **Presets** to your surface:

- **Slides**: next and previous slide or card, the parts of the song, and slides by number. The number of the slide on the screens is red.
- **Screens**: clear, logo or black screen, undo, and one button for each of your display presets.
- **Stage**: the Stage timer and a Stage message.

### Variables

| Variable | Contents |
| --- | --- |
| `title` | Title on the screens |
| `slide`, `slides` | Number of the slide on the screens, and how many slides the title has |
| `next_title`, `next_slide` | The slide that Next shows |
| `rundown` | Name of the rundown |
| `display_preset` | Display preset on the screens |
| `stage_message` | Text of the Stage message |
| `stage_timer` | Time left on the Stage timer |

### Problems

- **No answer**: make sure that myPresenter is open and that **Allow local network** is on. Windows can ask for permission for the network the first time.
- **Wrong token**: copy the token again. A new token in myPresenter replaces the old one.
- **Too old**: update myPresenter.

Report a problem on [GitHub](https://github.com/blackshrub/myPresenter/issues).
