#!/usr/bin/env bash

ionice -c 2 -n 0 yay_ncores all -Syy wkhtmltopdf-bin wkhtmltopdf-server python-pdfkit markdown2pdf-git wiki2pdf-git mediawiki-codeeditor-git python-mwcleric-git archwiki-tui-git wiki-js-git mediawiki-scribunto-git wikidoc-git labnote2-git oojs-ui-archlinux-git python-mwparserfromhell-git arch-wiki-dmenu-git commons-category-downloader-git  commons-downloader-git cutelyst-tutorial-git  --needed --noconfirm --mflags "--nocheck"
