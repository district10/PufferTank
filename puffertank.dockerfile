FROM vllm:r36.4.tegra-aarch64-cu126-22.04-cudnn
ARG DEBIAN_FRONTEND=noninteractive

RUN mkdir -p /puffertank
WORKDIR /puffertank

# Core system packages
RUN apt update && apt install -y git curl

# Workaround for nethack/minihack
ENV READTHEDOCS=True

# PufferLib
RUN git clone https://github.com/pufferai/pufferlib --branch 3.0 --depth=10

# Make CUDA available during build process for kernels
ENV TORCH_CUDA_ARCH_LIST=Turing 

# PyTorch and Jax
ENV UV_INDEX_URL=https://mirrors.ustc.edu.cn/pypi/simple
ENV PIP_INDEX_URL=https://mirrors.ustc.edu.cn/pypi/simple
ENV UV_INSTALLER_GITHUB_BASE_URL=https://ghfast.top/https://github.com
# RUN curl -LsSf https://astral.sh/uv/install.sh | sh -s -- --verbose
RUN curl --proto '=https' --tlsv1.2 -LsSf https://github.com/astral-sh/uv/releases/download/0.8.15/uv-installer.sh | sh
RUN . $HOME/.local/bin/env \
    && uv venv --python 3.12 --prompt 🐡 venv
RUN . $HOME/.local/bin/env \
    && . venv/bin/activate \
    && uv pip install torch torchvision torchaudio --index-url https://download.pytorch.org/whl/cu126
RUN . $HOME/.local/bin/env \
    && . venv/bin/activate \
    && uv pip install jax[cuda12]

RUN apt install -y sudo && touch ~/.sudo_as_admin_successful
RUN echo -e "setw -g mode-keys vi\nset -g status-keys vi" > ~/.tmux.conf
RUN . $HOME/.local/bin/env \
    && . venv/bin/activate \
    && sed -i 's/+ c_extension_paths +/+/g' pufferlib/setup.py \
    && NO_OCEAN=1 uv pip install -e pufferlib[train] --no-build-isolation

# Must install after pufferlib (Docker quirk with TORCH_CUDA_ARCH)
RUN apt install -y \
    build-essential curl git htop clang gdb llvm tmux psmisc software-properties-common sudo libglfw3

# Third party env deps
RUN apt install --no-install-recommends -y \
    # Nethack \
    autoconf libtool flex bison libbz2-dev 
RUN . $HOME/.local/bin/env \
    && . venv/bin/activate \
    && uv pip install \
    # Procgen mirror
    glfw==2.7

# CARBS hyperparam sweeps
RUN git clone --branch main --depth=10 https://github.com/pufferai/carbs \
    && . $HOME/.local/bin/env \
    && . venv/bin/activate \
    && uv pip install -e carbs

RUN apt install --no-install-recommends -y vim
COPY init.vim /root/.vimrc

# Run on container startup
COPY entrypoint.sh /root/entrypoint.sh
RUN chmod +x /root/entrypoint.sh
ENTRYPOINT ["/root/entrypoint.sh"]

# Bashrc
RUN echo "export PS1=$''" >> ~/.bashrc \
 && echo "export EDITOR=vim" >> ~/.bashrc \
 && echo "alias diff='diff --color --palette=':ad=36:de=31:ln=33''" >> ~/.bashrc \
 && echo "alias pip='uv pip'" >> ~/.bashrc \
 && echo ". /puffertank/venv/bin/activate" >> ~/.bashrc \
 && echo "cd /puffertank/pufferlib" >> ~/.bashrc

RUN apt clean
CMD ["/bin/bash"]
