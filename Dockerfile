FROM hashicorp/vault:1.21

USER root

# Install git python3
RUN apk add --no-cache git python3 py3-pip jq go libc6-compat

# Install Docker CLI tools; this image does not run a Docker daemon.
RUN apk add --no-cache docker-cli docker-cli-buildx

# Install cloud CLIs
RUN apk add --no-cache aws-cli

# Install npm
RUN apk add --no-cache nodejs-current npm
RUN npm install -g serverless

# Apply available Alpine security updates from the inherited Vault image.
RUN apk upgrade --no-cache

# Install tfswitch
RUN wget -q -O - https://raw.githubusercontent.com/warrensbox/terraform-switcher/release/install.sh | sh

# Install tgswitch
RUN wget -q -O - https://raw.githubusercontent.com/warrensbox/tgswitch/release/install.sh | sh

ENTRYPOINT [ "/bin/sh" ]
