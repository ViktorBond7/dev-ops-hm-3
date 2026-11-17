#!/bin/bash
set -e

sudo apt update

if ! command -v docker > /dev/null 2>&1; then 
    sudo apt install -y docker.io
    sudo usermod -aG docker "$USER"
else 
    echo "docker already installed"
fi

if ! command -v docker-compose > /dev/null 2>&1; then 
    sudo apt install -y docker-compose
else 
    echo "docker-compose already installed"
fi

if ! command -v python3 > /dev/null 2>&1; then 
    sudo apt install -y  python3 python3-pip python3-venv
else
    echo "Python already installed"
    python3 --version
fi

REQUIRED_PYTHON_VERSION=3.9

if ! command -v pip3 > /dev/null 2>&1 || python3 -m venv --help > /dev/null 2>&1; then
    sudo apt install -y python3-pip python3-venv
fi

CURRENT_PYTHON_VERSION=$(python3 --version | awk '{print $2}')

if [ "$CURRENT_PYTHON_VERSION" != "$REQUIRED_PYTHON_VERSION" ] && [ "$(printf '%s\n' "$REQUIRED_PYTHON_VERSION" "$CURRENT_PYTHON_VERSION" | sort -V | head -n1)" = "$CURRENT_PYTHON_VERSION" ]; then
    sudo apt install -y --only-upgrade python3
fi

if [ ! -d "venv" ]; then
    python3 -m venv venv
fi

if ! venv/bin/pip show django > /dev/null 2>&1; then 
    venv/bin/pip install  django
else 
    echo "django already installed"
fi

