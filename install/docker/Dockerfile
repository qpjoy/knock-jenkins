# Jenkins Docker Image - Simplified
# Based on official LTS version

FROM jenkins/jenkins:lts-jdk17

# Switch to root for installation
USER root

# Set timezone
ENV TZ=Asia/Shanghai
RUN ln -snf /usr/share/zoneinfo/$TZ /etc/localtime && echo $TZ > /etc/timezone

# Install basic dependencies
RUN apt-get update && apt-get install -y --no-install-recommends \
    curl \
    git \
    make \
    wget \
    unzip \
    && rm -rf /var/lib/apt/lists/*

# Install Docker CLI
RUN curl -fsSL https://download.docker.com/linux/debian/gpg | gpg --dearmor -o /usr/share/keyrings/docker-archive-keyring.gpg \
    && echo "deb [arch=amd64 signed-by=/usr/share/keyrings/docker-archive-keyring.gpg] https://download.docker.com/linux/debian bookworm stable" > /etc/apt/sources.list.d/docker.list \
    && apt-get update \
    && apt-get install -y docker-ce-cli \
    && rm -rf /var/lib/apt/lists/*

# Switch back to jenkins user
USER jenkins

# Install plugins
COPY --chown=jenkins:jenkins plugins.txt /usr/share/jenkins/ref/plugins.txt
RUN jenkins-plugin-cli --plugin-file /usr/share/jenkins/ref/plugins.txt || true

# Copy JCasC configuration
COPY --chown=jenkins:jenkins casc/ /var/jenkins_home/casc_configs/

# Set JCasC config path
ENV CASC_JENKINS_CONFIG=/var/jenkins_home/casc_configs

# Skip setup wizard
ENV JAVA_OPTS="-Djenkins.install.runSetupWizard=false -Xmx1g"

EXPOSE 8080 50000
