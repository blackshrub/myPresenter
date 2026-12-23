# Security

Please do not open a public issue for a security problem. Use [private reporting on GitHub](https://github.com/blackshrub/myPresenter/security/advisories/new). If you have no GitHub account, write to privacy@gerejaku.org.

Tell us which version you use, what an attacker could do, and the steps that show it. We aim to answer within seven days. We name you in the release notes if you want that.

Only the newest version gets fixes. The app downloads updates by itself and installs them when the operator restarts it.

These parts deserve the most attention:

- the gateway (`gateway/`), which connects phones and planners over the internet
- the access rules between a booth, its operators, its planners and a guest speaker
- imported files: PPTX, PDF, ProPresenter libraries, pictures and video
- the update process

Please test on your own installation, and never on the server of a church.
