# Try dataden without WSL: Ubuntu 24.04 with dataden installed from this checkout (uncommitted
# edits included), sample files in ~/demo and a fake Pulsar cluster. Built and run by tests/try.sh.
FROM ubuntu:24.04
ENV DEBIAN_FRONTEND=noninteractive LANG=C.UTF-8 TERM=xterm-256color
RUN apt-get update -qq && apt-get install -y -qq sudo curl ca-certificates git lsb-release python3 \
      fonts-jetbrains-mono >/dev/null \
 && useradd -m -s /bin/bash analyst && echo 'analyst ALL=(ALL) NOPASSWD:ALL' >/etc/sudoers.d/analyst
USER analyst
ENV USER=analyst
WORKDIR /home/analyst

# The slow part first, so rebuilds after a code change take about a minute.
RUN NONINTERACTIVE=1 /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)" >/dev/null
COPY --chown=analyst packages/Brewfile /tmp/Brewfile
RUN HOMEBREW_NO_ENV_HINTS=1 /home/linuxbrew/.linuxbrew/bin/brew bundle --quiet --file /tmp/Brewfile >/dev/null

COPY --chown=analyst . /home/analyst/dataden
# Commit any local edits inside the image only, so `dataden update` and doctor see a clean checkout.
RUN git -C dataden add -A \
 && { git -C dataden diff --cached --quiet || git -C dataden -c user.name=try -c user.email=try@example.invalid commit -qm 'Local changes (try image)'; } \
 && DATADEN_GIT_NAME="Ada Lovelace" DATADEN_GIT_EMAIL=ada@example.invalid dataden/install.sh --yes >/tmp/install.log 2>&1 \
 || { tail -40 /tmp/install.log; exit 1; }

RUN mkdir -p demo/specs \
 && cp dataden/tests/specs/diff/orders-v*.asyncapi.yaml dataden/tests/specs/valid/customers.openapi.yaml demo/specs/ \
 && printf 'date,region,product,amount\n2026-12-01,north,coffee,12.50\n2026-12-01,south,tea,8.00\n2026-12-02,north,tea,7.25\n2026-12-02,east,coffee,15.00\n2026-12-03,south,coffee,11.75\n' >demo/sales.csv \
 && /home/linuxbrew/.linuxbrew/bin/uv run -q --no-project --with openpyxl python -c 'import csv, openpyxl; wb = openpyxl.Workbook(); ws = wb.active; ws.title = "Sales"; [ws.append(r) for r in csv.reader(open("demo/sales.csv"))]; wb.save("demo/sales.xlsx")' 
ENTRYPOINT ["/home/analyst/dataden/tests/try/entrypoint.sh"]
