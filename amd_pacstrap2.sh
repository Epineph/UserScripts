#!/usr/bin/env bash

gen_log sudo pacstrap -P -K /mnt base base-devel power-profiles-daemon archlinux-keyring archiso arch-install-scripts archinstall vulkan-radeon mesa libdrm radeontool rustup \
	lsof strace rsync reflector linux linux-headers linux-firmware alsa-utils \
	efibootmgr networkmanager cpupower thermald sudo nano neovim mtools \
	dosfstools pacrunner java-runtime java-environment java-rhino amd-ucode xdg-user-dirs xdg-utils \
	python-scipy python-pandas lldb gdb cmake \
	ninja zip unzip lzop lz4 exfatprogs ntfs-3g xorg-xauth \
	git github-cli devtools wget curl coreutils iptables inetutils \
	openssh lvm2 torchvision qt5 qt6 qt5-base qt6-base vulkan-headers \
	vulkan-extra-layers volk vkmark vkd3d spirv-tools vulkan-mesa-layers vulkan-tools vulkan-utility-libraries \
	mesa-demos archiso arch-install-scripts archinstall uutils-coreutils progress grub \
	glib2-devel glibc-locales gcc-fortran gcc libcap-ng libcurl-compat libcurl-gnutls libgccjit \
	fuse3 freetype2 libisoburn os-prober minizip lzo libxcrypt-compat libxcrypt \
	xca tpm2-tss-engine tpm2-openssl ruby python-pyopenssl pkcs11-provider \
	perl-crypt-openssl-rsa extra-cmake-modules corrosion git-bug git-cinnabar \
	git-cliff git-crypt git-delta git-evtag git-filter-repo git-grab git-lfs gitea \
	gitg tk perl-libwww perl-term-readkey perl-io-socket-ssl perl-authen-sasl perl-mediawiki-api perl-datetime-format-iso8601 \
	perl-lwp-protocol-https perl-cgi subversion xf86-video-amdgpu amd-ucode xdg-user-dirs xdg-utils hipify-clang tensorflow-opt icu \
	egl-gbm egl-wayland egl-x11 openipmi openpgl openvkl throttled \
	tipp10 vpl-gpu-rt singular polymake planarity pari normaliz nauty \
	mpfi libxaw libmpc libsemigroups fplll cddlib c-xsc bliss \
	sof-firmware goreleaser black-hole-solver lsd opam ocaml-bigarray-compat ocaml \
	ocaml-pp ocaml-re ocaml-fmt ocaml-bos ocaml-gen ocaml-num ocaml-seq ocaml-csexp \
	ocaml-pcre2 ocaml-base ocamlbuild swi-prolog darcs powerline-fonts nerd-fonts awesome-terminal-fonts \
	vim-powerline python-trio python-uvloop pari-elldata pari-galpol \
	pkgfile bash bash-completion bat blas-openblas bluez boost-libs btrfs-progs \
	bzip2 ca-certificates cairo ccid clang cppzmq dav1d dav1d-doc \
	db db5.3 dconf debuginfod dhcpcd diffutils dnsmasq e2fsprogs \
	ed edk2-ovmf erofsfuse evince exo ffmpeg fftw fftw-openmpi \
	firewalld flite fluidsynth freeglut freetds frei0r-plugins gcr gd \
	gdbm gdk-pixbuf2 geoclue ghostscript git-zsh-completion python-psutil libnotify \
	gvfs-wsdd gvfs-nfs gvfs-mtp gvfs-gphoto2 gvfs-goa gvfs-dnssd \
	gvfs-afc udftools nilfs-utils less udisks2-docs udisks2-lvm2 udisks2-btrfs \
	libblockdev-nvdimm libblockdev-mpath libblockdev-lvm libblockdev-dm libblockdev-btrfs gtk4 opencv gavl \
	devil openresolv glusterfs nlohmann-json fast_float proj \
	postgresql-libs pdal paraview-catalyst opencascade netcdf liblas libharu gdal \
	cgns alembic adios2 viskores ospray openimagedenoise gl2ps \
	wofi wmenu dmenu bemenu glibc glu gnupg gnutls \
	graphite-docs grep gst-libav gst-plugin-pipewire gst-plugins-bad gst-plugins-good gst-plugins-ugly gtest \
	gtk3 guile gvfs hspell hunspell iio-sensor-proxy imagemagick \
	iwd jasper-doc jsoncpp-doc kde-cli-tools kguiaddons kwallet5 kwayland5 kwindowsystem \
	ladspa lesspipe lib32-gcc-libs libarchive libbpf libdecor libdvdcss libevent \
	libfbclient libffado libfido2 libgit2-glib-docs libheif libinput-tools libjpeg-turbo libldap \
	libmicrohttpd libmysofa libopenraw libp11-kit libpng libpwquality libsecret \
	libusb libwebp libwebp-utils libwmf libx11 libxau libxkbcommon-x11 libxml2 \
	linux-firmware-liquidio litehtml llvm lua lua51-lgi avahi glib-networking glslang \
	gnome-keyring graphite libasyncns libnet librsvg lm_sensors man mariadb-libs \
	memcached mercurial modemmanager nftables nss nss-mdns nuspell nvchecker \
	openjpeg2 openmp openssl org.freedesktop.secrets pam pango pcmanfm perl \
	perl-datetime-format-builder perl-file-homedir perl-file-mimeinfo perl-locale-gettext perl-net-dbus perl-tk perl-x11-protocol polkit \
	postgresql ppp psutils python-beautifulsoup4 \
	qemu-desktop qrencode qt5-declarative qt5-wayland qt5-x11extras qt6-5compat qt6-declarative \
	qt6-quick3d qt6-serialport quota-tools rav1e realtime-privileges rtkit sdl sh \
	smtp-forwarder sndio speech-dispatcher sqlite svt-av1 systemd-sysvcompat tcl tpm2-tss \
	unixodbc util-linux valkey vulkan-driver wayland xsel xz zlib \
	make mariadb mupdf-tools mypy netpbm onetbb opencl-driver opengl-man-pages \
	openmpi ostra-cg parallel-docs pcsclite perl-archive-zip python-cairo \
	python-inflect python-libevdev python-pandas-datareader python-pynvim \
	python-systemd qt5-graphicaleffects qt5-svg qt6-svg rrdtool ruby-docs ruby-stdlib \
	samba scx-scheds sdl2 tpm2-abrmd tree-sitter which wireless-regdb wl-clipboard \
	words x11-ssh-askpass xcb-util-wm xclip comgr intel-media-sdk mkinitcpio-nfs-utils opencl-headers \
	openucc prrte-docs pyside6 python-certifi python-distributed \
	r rdma-core ruby-bundled-gems ruby-default-gems systemd-ukify wpa_supplicant \
	x264 xterm tectonic texlive-basic texlive-bibtexextra texlive-bin texlive-binextra \
	texlive-fontsextra texlive-fontsrecommended texlive-fontutils texlive-formatsextra \
	texlive-humanities texlive-langenglish texlive-langeuropean texlive-langgreek \
	texlive-langother texlive-latex texlive-latexextra texlive-latexrecommended \
	texlive-luatex texlive-mathscience texlive-metapost texlive-pictures \
	texlive-plaingeneric texlive-pstricks texlive-publishers texlive-xetex \
	pybind11 python-networkx python-scikit-build-core python-gmpy2 python-mpmath \
	python-sympy embree scip lrs mongo-c-driver perl-term-readline-gnu \
	perl-ffi-checklib perl-file-chdir perl-path-tiny perl-alien-build \
	perl-alien-libxml2 perl-xml-namespacesupport perl-xml-sax-base \
	perl-xml-sax perl-xml-libxml perl-xml-libxslt perl-xml-writer \
	polymake libass rubberband ffmpeg openjph qt6-webengine \
	qt6-multimedia qt6-multimedia-ffmpeg opencascade libsixel \
	libxpresent mujs uchardet mpv mpv-mpris gst-libav \
	frei0r-plugins ffmpegthumbnailer chromaprint qt6-webview \
	faac faad2 libavtp libdca libgme raptor liblrdf libltc \
	libmicrodns mjpegtools neon rtmpdump graphicsmagick zbar \
	zvbi zint zxing-cpp gst-plugins-bad qt6-speech \
	qt6-virtualkeyboard tipp10 zshdb

python-html5lib
python-httpx
python-hypothesis
python-jq
python-jsonschema
python-keyring
python-libarchive-c
python-libblockdev
python-lilv
python-lxml-docs
python-lxml-html-clean
python-lz4
python-markdown
python-mpi4py
python-mysqlclient
python-netifaces
python-numba
python-numexpr
python-olefile
python-onnxscript
python-openpyxl
python-paramiko
python-pip
python-pipx
python-prettytable
python-psycopg2
python-pyaml
python-pyarrow
python-pydot
python-pygit2
python-pygraphviz
python-pyinotify
python-pymysql
python-pyqt5
python-pyqt6
python-pysocks
python-pytables
python-pyzmq
python-qtpy
python-railroad-diagrams
python-rdflib
python-reportlab
python-smbprotocol
python-snappy
python-sqlalchemy
python-symengine
python-tabulate
python-toml
python-tqdm
python-twisted
python-uharfbuzz
python-unicodedata2
python-volume_key
python-wxpython
python-xarray
python-xlrd
python-xlsxwriter
python-xlwt
python-xxhash
python-zopfli
python-zstandard
qemu-block-iscsi
qemu-chardev-baum
qemu-docs
qemu-emulators-full
qemu-full
qemu-hw-s390x-virtio-gpu-ccw
qemu-pr-helper
qemu-system-aarch64
qemu-system-alpha
qemu-system-arm
qemu-system-avr
qemu-system-hexagon
qemu-system-hppa
qemu-system-m68k
qemu-system-microblaze
qemu-system-mips
qemu-system-or1k
qemu-system-ppc
qemu-system-riscv
qemu-system-rx
qemu-system-s390x
qemu-system-sh4
qemu-system-sparc
qemu-system-tricore
qemu-system-xtensa
qemu-tests
qemu-tools
qemu-user
qemu-user-static
qemu-vmsr-helper
rccl
rocm-flang
rocm-language-runtime
rocm-llvm-headers
rocm-llvm-static
rocm-llvm-tools
rocm-openmp
rpmextract
sbsigntools
seabios-docs
serd-docs
smartmontools
sord-docs
sratom-docs
switcheroo-control
tailspin
tea
tensorboard
tesseract-data-amh
tesseract-data-ara
tesseract-data-asm
tesseract-data-aze
tesseract-data-aze_cyrl
tesseract-data-bel
tesseract-data-ben
tesseract-data-bod
tesseract-data-bos
tesseract-data-bre
tesseract-data-bul
tesseract-data-cat
tesseract-data-ceb
tesseract-data-ces
tesseract-data-chi_sim
tesseract-data-chi_tra
tesseract-data-chr
tesseract-data-cos
tesseract-data-cym
tesseract-data-dan
tesseract-data-dan_frak
tesseract-data-deu
tesseract-data-deu_frak
tesseract-data-div
tesseract-data-dzo
tesseract-data-ell
tesseract-data-eng
tesseract-data-enm
tesseract-data-epo
tesseract-data-equ
tesseract-data-est
tesseract-data-eus
tesseract-data-fao
tesseract-data-fas
tesseract-data-fil
tesseract-data-fin
tesseract-data-fra
tesseract-data-frk
tesseract-data-frm
tesseract-data-fry
tesseract-data-gla
tesseract-data-gle
tesseract-data-glg
tesseract-data-grc
tesseract-data-guj
tesseract-data-hat
tesseract-data-heb
tesseract-data-hin
tesseract-data-hrv
tesseract-data-hun
tesseract-data-hye
tesseract-data-iku
tesseract-data-ind
tesseract-data-isl
tesseract-data-ita
tesseract-data-ita_old
tesseract-data-jav
tesseract-data-jpn
tesseract-data-jpn_vert
tesseract-data-kan
tesseract-data-kat
tesseract-data-kat_old
tesseract-data-kaz
tesseract-data-khm
tesseract-data-kir
tesseract-data-kmr
tesseract-data-kor
tesseract-data-kor_vert
tesseract-data-lao
tesseract-data-lat
tesseract-data-lav
tesseract-data-lit
tesseract-data-ltz
tesseract-data-mal
tesseract-data-mar
tesseract-data-mkd
tesseract-data-mlt
tesseract-data-mon
tesseract-data-mri
tesseract-data-msa
tesseract-data-mya
tesseract-data-nep
tesseract-data-nld
tesseract-data-nor
tesseract-data-oci
tesseract-data-ori
tesseract-data-pan
tesseract-data-pol
tesseract-data-por
tesseract-data-pus
tesseract-data-que
tesseract-data-ron
tesseract-data-rus
tesseract-data-san
tesseract-data-sin
tesseract-data-slk
tesseract-data-slk_frak
tesseract-data-slv
tesseract-data-snd
tesseract-data-spa
tesseract-data-spa_old
tesseract-data-sqi
tesseract-data-srp
tesseract-data-srp_latn
tesseract-data-sun
tesseract-data-swa
tesseract-data-swe
tesseract-data-syr
tesseract-data-tam
tesseract-data-tat
tesseract-data-tel
tesseract-data-tgk
tesseract-data-tgl
tesseract-data-tha
tesseract-data-tir
tesseract-data-ton
tesseract-data-tur
tesseract-data-uig
tesseract-data-ukr
tesseract-data-urd
tesseract-data-uzb
tesseract-data-uzb_cyrl
tesseract-data-vie
tesseract-data-yid
tesseract-data-yor
texlive-bin
texlive-binextra
texlive-fontsrecommended
texlive-latex
texlive-latexrecommended
unrar
unrtf
usb_modeswitch
wireplumber-docs
wireplumber-system-services # Log says "System daemon (not recommended)".
xarchiver
xorg-fonts-misc
xorg-mkfontscale
xorg-server
xorg-server-devel
xorg-xset
zix-docs
zsh-autosuggestions
zsh-completions
zsh-doc
zsh-history-substring-search
zsh-lovers
zsh-syntax-highlighting
python-google-re2
python-gpgme
python-graphviz
pyalpm
python-aiohttp
python-awesomeversion
python-babel
python-better-exceptions
python-blosc
python-bottleneck
python-brotli
python-brotlicffi
python-cairocffi
python-cchardet
python-chardet
python-cssselect
python-cupy
python-dnspython
python-dotenv
python-email-validator
pkcs11-helper
podofo
p7zip
pandoc
papers
pari-galdata
pari-seadata
perl-dbd-mariadb
perl-file-find-rule
perl-test-pod
odt2txt
ntfsprogs
linux-firmware-marvell
linux-firmware-mellanox
linux-firmware-nfp
linux-firmware-qcom
linux-firmware-qlogic
logrotate
luit
lv2-docs
lv2-example-plugins
mariadb-pam
mediainfo
mingw-w64-gcc
nano-syntax-highlighting
nccl
nerd-fonts
netcdf-cxx
netcdf-fortran
judy
kded
kdoctools
kinfocenter
kio-extras
kio-fuse
kwalletmanager
libid3tag
libraw
libreoffice-fresh
libtraceevent-docs
libtracefs-docs
libultrahdr
ipython
a2jmidid
aarch64-linux-gnu-gcc
anari-sdk
antiword
apparmor
appstream
arrow
aspell
audiocd-kio
audispd-plugins
audispd-plugins-zos
avahi-bookmarks
avahi-gtk
avisynthplus
benchmark
cabextract
catdoc
cdrtools
cfitsio
drkonqi
espeak-ng
fastjar
festival
firewall-applet
firewall-config
firewalld-test
galera
gamemode
gitea-runner
glew
glfw
graphviz
grml-zsh-config
gst-plugin-gtk
gst-plugin-hip
gst-plugin-msdk
gst-plugin-onnx
gst-plugin-opencv
gst-plugin-qml6
gst-plugin-qmlgl
gst-plugin-qsv
gst-plugin-svthevcenc
gst-plugin-va
gst-plugin-wpe2
kded
kdoctools
kinfocenter
kio-extras
kio-fuse
kwalletmanager
libid3tag
libraw
libreoffice-fresh
libtraceevent-docs
libtracefs-docs
libultrahdr
ipython
a2jmidid
aarch64-linux-gnu-gcc
anari-sdk
antiword
apparmor
appstream
arrow
aspell
audiocd-kio
audispd-plugins
audispd-plugins-zos
avahi-bookmarks
avahi-gtk
avisynthplus
benchmark
cabextract
catdoc
cdrtools
cfitsio
drkonqi
espeak-ng
fastjar
festival
firewall-applet
firewall-config
firewalld-test
galera
gamemode
gitea-runner
glew
glfw
graphviz
grml-zsh-config
gst-plugin-gtk
gst-plugin-hip
gst-plugin-msdk
gst-plugin-onnx
gst-plugin-opencv
gst-plugin-qml6
gst-plugin-qmlgl
gst-plugin-qsv
gst-plugin-svthevcenc
gst-plugin-va
gst-plugin-wpe2
python-symengine
ipython
python-pygraphviz
python-pydot
python-lxml
gst-plugin-svthevcenc
gst-plugin-wpe2
paraview-catalyst
openvdb
adios2
anari-sdk
graphviz
