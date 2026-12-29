# 日本語組版の道具だけを入れたイメージ。スタイルは入れず、実行のたびにこのリポジトリから読む。
ARG BASE=docker.io/library/debian:13.8-slim
FROM ${BASE}

# 推奨パッケージは入れない。TeXの説明書だけで大きく増えるため。
RUN apt-get update \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
      texlive-luatex texlive-lang-japanese texlive-latex-extra \
      fonts-noto-cjk fonts-noto-cjk-extra librsvg2-bin pandoc python3 mupdf-tools \
 && rm -rf /var/lib/apt/lists/* \
 && dpkg-query -W -f='${Package} ${Version}\n' > /versions.txt

# 本文のかなの書体（さらら明朝 Light）。Debianにないので、このリポジトリのfonts/に置いたものを使う。
# 書体を替えたら下のsha256も替える。
COPY fonts /usr/local/share/fonts/kumihan
RUN cd /usr/local/share/fonts/kumihan && chmod 644 * \
 && echo '8859efa002b35106a6f01b1341f6441e4002bb9c21cfdc89296505688a856fbb  SararaL.otf' | sha256sum -c

# 書体の索引は作るのに1分ほどかかるので、見本を1つ組んで先に作っておく。
# スタイルか道具が壊れていれば、ここで止まる。
ENV TEXMFVAR=/var/cache/texmf LANG=C.UTF-8
COPY bin /kumihan/bin
COPY style /kumihan/style
COPY test /kumihan/test
RUN mkdir /out && python3 /kumihan/test/make_sample.py /tmp/sample \
 && KUMIHAN_VAULT_DIR=/tmp/sample /kumihan/bin/md2pdf 見本.md 見本.pdf \
 && chmod -R a+rwX /var/cache/texmf && rm -rf /tmp/sample /out/* /kumihan
