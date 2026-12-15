# Plan
## python3.13-venv.sh

```bash
OWN_REPO_DIR="$HOME/my_repos"
mkdir -p "$HOME/.local/share/venvs"
```


```sh
python3.13 -m venv \
  "$HOME/.local/share/venvs/vscode-tools" 
```


cd "$HOME/my_repos/UserScripts"

mkdir -p .vscode

cat <<'EOF' > ".vscode/settings.json



{
  "pylint.interpreter": [
    "${userHome}/.local/share/venvs/vscode-tools/bin/python"
  ],
  "pylint.importStrategy": "useBundled",

  "black-formatter.interpreter": [
    "${userHome}/.local/share/venvs/vscode-tools/bin/python"
  ],
  "black-formatter.importStrategy": "useBundled"
}


