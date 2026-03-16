#!/bin/bash
# G1 29DoF 键盘控制 Sim2Sim 一键安装脚本
# 适用于 Ubuntu 20.04/22.04 (x86_64)

set -e  # 遇到错误立即退出

WORK_DIR="$HOME/robot_ws"
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# 检查架构
ARCH=$(uname -m)
if [ "$ARCH" != "x86_64" ]; then
    log_warn "检测到架构: $ARCH"
    log_warn "本脚本仅支持 x86_64，ARM64/aarch64 可能存在兼容性问题"
    read -p "是否继续? (y/N) " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        exit 1
    fi
fi

# 解析命令行参数
SKIP_DEPS=0
SKIP_MUJOCO=0
SKIP_SDK2=0
SKIP_RLLAB=0
MUJOCO_ONLY=0

while [[ $# -gt 0 ]]; do
    case $1 in
        --skip-deps)
            SKIP_DEPS=1
            shift
            ;;
        --skip-mujoco)
            SKIP_MUJOCO=1
            shift
            ;;
        --skip-sdk2)
            SKIP_SDK2=1
            shift
            ;;
        --skip-rllab)
            SKIP_RLLAB=1
            shift
            ;;
        --mujoco-only)
            MUJOCO_ONLY=1
            shift
            ;;
        -h|--help)
            echo "用法: $0 [选项]"
            echo ""
            echo "选项:"
            echo "  --skip-deps      跳过系统依赖安装"
            echo "  --skip-mujoco    跳过 MuJoCo 下载和编译"
            echo "  --skip-sdk2      跳过 unitree_sdk2 安装"
            echo "  --skip-rllab     跳过 unitree_rl_lab 克隆和编译"
            echo "  --mujoco-only    仅安装 MuJoCo (跳过其他)"
            echo "  -h, --help       显示此帮助信息"
            exit 0
            ;;
        *)
            log_error "未知选项: $1"
            exit 1
            ;;
    esac
done

if [ "$MUJOCO_ONLY" -eq 1 ]; then
    SKIP_DEPS=1
    SKIP_SDK2=1
    SKIP_RLLAB=1
fi

log_info "=========================================="
log_info "G1 29DoF 键盘控制 Sim2Sim 安装脚本"
log_info "工作目录: $WORK_DIR"
log_info "=========================================="
echo

# ========================================
# 1. 安装系统依赖
# ========================================
if [ "$SKIP_DEPS" -eq 0 ]; then
    log_info "[1/5] 安装系统依赖..."
    sudo apt update
    sudo apt install -y \
        build-essential cmake git pkg-config \
        libyaml-cpp-dev libboost-all-dev libeigen3-dev \
        libspdlog-dev libfmt-dev libglfw3-dev \
        python3-pip wget
    log_info "系统依赖安装完成"
else
    log_info "[1/5] 跳过系统依赖安装"
fi
echo

# ========================================
# 2. 创建工作目录
# ========================================
log_info "[2/5] 创建工作目录..."
mkdir -p "$WORK_DIR"
cd "$WORK_DIR"
log_info "工作目录: $WORK_DIR"
echo

# ========================================
# 3. 安装 unitree_sdk2
# ========================================
if [ "$SKIP_SDK2" -eq 0 ]; then
    log_info "[3/5] 安装 unitree_sdk2..."

    if [ -d "$WORK_DIR/unitree_sdk2" ]; then
        log_warn "unitree_sdk2 目录已存在，跳过克隆"
    else
        git clone https://github.com/unitreerobotics/unitree_sdk2.git
    fi

    cd "$WORK_DIR/unitree_sdk2"
    mkdir -p build && cd build
    cmake .. -DBUILD_EXAMPLES=OFF
    make -j$(nproc)
    sudo make install
    sudo ldconfig

    # 验证安装
    if [ -d "/usr/local/include/ddscxx" ] && [ -d "/usr/local/include/iceoryx" ]; then
        log_info "unitree_sdk2 安装成功"
    else
        log_error "unitree_sdk2 安装失败，请检查"
        exit 1
    fi
else
    log_info "[3/5] 跳过 unitree_sdk2 安装"
fi
echo

# ========================================
# 4. 安装 MuJoCo
# ========================================
if [ "$SKIP_MUJOCO" -eq 0 ]; then
    log_info "[4/5] 安装 MuJoCo 3.3.6..."

    # 下载 MuJoCo
    MUJOCO_DIR="$HOME/.mujoco"
    MUJOCO_VERSION="3.3.6"
    MUJOCO_FILE="mujoco-${MUJOCO_VERSION}-linux-x86_64.tar.gz"

    mkdir -p "$MUJOCO_DIR"

    if [ -d "$MUJOCO_DIR/mujoco-${MUJOCO_VERSION}" ]; then
        log_warn "MuJoCo ${MUJOCO_VERSION} 已存在，跳过下载"
    else
        log_info "下载 MuJoCo ${MUJOCO_VERSION}..."
        cd "$MUJOCO_DIR"

        if [ ! -f "$MUJOCO_FILE" ]; then
            wget "https://github.com/google-deepmind/mujoco/releases/download/${MUJOCO_VERSION}/${MUJOCO_FILE}"
        fi

        log_info "解压 MuJoCo..."
        tar -xzf "$MUJOCO_FILE"
        rm -f "$MUJOCO_FILE"
    fi

    # 克隆 unitree_mujoco
    if [ -d "$WORK_DIR/unitree_mujoco" ]; then
        log_warn "unitree_mujoco 目录已存在，跳过克隆"
    else
        git clone https://github.com/unitreerobotics/unitree_mujoco.git
    fi

    # 创建软链接并编译
    cd "$WORK_DIR/unitree_mujoco/simulate"
    if [ ! -L "mujoco" ]; then
        ln -s "$MUJOCO_DIR/mujoco-${MUJOCO_VERSION}" mujoco
    fi

    mkdir -p build && cd build
    cmake ..
    make -j$(nproc)

    # 配置文件
    log_info "配置 MuJoCo..."
    cat > "$WORK_DIR/unitree_mujoco/simulate/config.yaml" << 'EOF'
robot: "g1"
robot_scene: "scene_29dof.xml"
domain_id: 0
interface: "lo"

use_joystick: 0
joystick_type: "xbox"
joystick_device: "/dev/input/js0"
joystick_bits: 16

print_scene_information: 1
enable_elastic_band: 1
EOF

    log_info "MuJoCo 安装完成"
else
    log_info "[4/5] 跳过 MuJoCo 安装"
fi
echo

# ========================================
# 5. 安装 unitree_rl_lab
# ========================================
if [ "$SKIP_RLLAB" -eq 0 ]; then
    log_info "[5/5] 安装 unitree_rl_lab..."

    if [ -d "$WORK_DIR/unitree_rl_lab" ]; then
        log_warn "unitree_rl_lab 目录已存在，跳过克隆"
    else
        git clone https://github.com/unitreerobotics/unitree_rl_lab.git
    fi

    # 修改 deploy.yaml - 启用键盘速度命令
    DEPLOY_YAML="$WORK_DIR/unitree_rl_lab/deploy/robots/g1_29dof/config/policy/velocity/v0/params/deploy.yaml"
    if [ -f "$DEPLOY_YAML" ]; then
        log_info "修改 deploy.yaml 启用键盘速度命令..."
        sed -i 's/velocity_commands:/keyboard_velocity_commands:/g' "$DEPLOY_YAML"
        log_info "deploy.yaml 修改完成"
    else
        log_warn "未找到 deploy.yaml，请手动检查"
    fi

    # 编译 g1_ctrl
    log_info "编译 g1_ctrl..."
    cd "$WORK_DIR/unitree_rl_lab/deploy/robots/g1_29dof"
    mkdir -p build && cd build
    cmake ..
    make -j$(nproc)

    log_info "g1_ctrl 编译完成"
else
    log_info "[5/5] 跳过 unitree_rl_lab 安装"
fi
echo

# ========================================
# 6. 设置环境变量
# ========================================
log_info "配置环境变量..."

ONNXRUNTIME_PATH="$WORK_DIR/unitree_rl_lab/deploy/thirdparty/onnxruntime-linux-x64-1.22.0/lib"

# 检查是否已添加到 .bashrc
if ! grep -q "$ONNXRUNTIME_PATH" "$HOME/.bashrc"; then
    echo "export LD_LIBRARY_PATH=$ONNXRUNTIME_PATH:\$LD_LIBRARY_PATH" >> "$HOME/.bashrc"
    log_info "已将 LD_LIBRARY_PATH 添加到 ~/.bashrc"
    log_warn "请运行 'source ~/.bashrc' 使环境变量生效"
else
    log_info "LD_LIBRARY_PATH 已在 ~/.bashrc 中"
fi
echo

# ========================================
# 完成
# ========================================
log_info "=========================================="
log_info "安装完成！"
log_info "=========================================="
echo
log_info "运行方式:"
echo ""
echo "  终端 A (MuJoCo):"
echo "    cd $WORK_DIR/unitree_mujoco/simulate/build"
echo "    ./unitree_mujoco"
echo ""
echo "  终端 B (g1_ctrl):"
echo "    export LD_LIBRARY_PATH=$ONNXRUNTIME_PATH:\$LD_LIBRARY_PATH"
echo "    cd $WORK_DIR/unitree_rl_lab/deploy/robots/g1_29dof/build"
echo "    ./g1_ctrl --network lo"
echo ""
log_info "键盘控制:"
echo "  状态切换 (在 g1_ctrl 终端): 0=Passive, 1=FixStand, 2=Velocity"
echo "  速度控制 (在 g1_ctrl 终端, 按住): W=前, S=后, A=左, D=右, Q=左转, E=右转"
echo "  挂带控制 (在 MuJoCo 窗口): 7=放下, 8=吊起, 9=启用/释放"
echo ""
log_info "详细文档请查看: $WORK_DIR/README_G1_KEYBOARD.md"
