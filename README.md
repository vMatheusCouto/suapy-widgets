# suapy-widgets

Native macOS widgets for your college classes, using data from [SUAP](https://suap.ifrn.edu.br).

![Class widgets on a macOS desktop](docs/widgets.png)

## Install

Requires macOS 26 or later, Xcode 26 or later, and an Apple Development certificate. A free Apple ID works: add it in Xcode > Settings > Accounts, then create the certificate under Manage Certificates.

```bash
git clone https://github.com/vMatheusCouto/suapy-widgets.git
cd suapy-widgets
./install.sh
```

This installs an app called **Aulas**. Sign in with your SUAP account when it opens. To update, run `git pull && ./install.sh`.

## Add a widget

The app installs every widget. To put one on your desktop, right-click the desktop, choose **Edit Widgets**, search for **Aulas** and drag in the one you want:

| Widget | Sizes | Shows |
|---|---|---|
| Próxima aula | Small, medium | Current or next class, with room and time |
| Aulas do dia | Medium, large | Classes for today or the next class day |
| Semana | Large, extra large | Weekly timetable |
| Avaliações | Small, medium | Upcoming exams and assignments |
| Frequência e notas | Medium, large | Attendance, absences and averages |
| Histórico de aulas | Small, medium | GitHub-style attendance history |

Class times vary by campus. Adjust them in the app under **Ajustes > Horários**.

## Uninstall

Sign out under **Ajustes > Geral**, quit the app, then run:

```bash
rm -rf ~/Applications/Aulas.app
```

## Credits

SUAP endpoints based on [suapy](https://github.com/kellyson71/suapy). Not affiliated with IFRN or SUAP.
