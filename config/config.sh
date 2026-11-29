#!/bin/bash
KVER=${KVER:-$(uname -r | cut -d- -f3)}
[ -f /root/.update ] || echo 0 >/root/.update
num=$(cat /root/.update)
gitupd=$(curl -sL https://raw.githubusercontent.com/sam0402/ArchQ/main/update)

temp=$(sensors | grep 'Core 0' | awk '{print $3}')
ipaddr=$(ip -o addr | grep en | awk 'NR == 1 {print $4}')
MENU=''
[[ "$gitupd" -gt "$num" || -z $num ]] && MENU+='U Update '
pacman -Q mpd >/dev/null 2>&1 && MENU+='D MPD '
pacman -Q squeezelite >/dev/null 2>&1 && ! systemctl is-active --quiet pcmrecv && {
MENU+='S Squeezelite '
    PCMSQZ=Squeezelite
}

pacman -Q pcmrecv >/dev/null 2>&1 && ! systemctl is-active --quiet squeezelite && {
    MENU+='S Pcmrecv '
    PCMSQZ=Pcmrecv
}

pacman -Q shairport-sync >/dev/null 2>&1 && MENU+='A Airplay '
awk '/^HugePages_Total:/ {f=1; exit !($2 >= 512)} END {if (!f) exit 1}' /proc/meminfo && MENU+='G HugePages ' || MENU+='G DataCache '
if [ -f /root/.advence ]; then
   MENU2='R "abCDe ripper" P Player O Server I "Service mode" J "Backup/Restore" C "CPU frequency" Z "Format/0 Wipe" N "NFS mount" B "SMB/CIFS mount" E Network V "NFS Server" Y Bcache T Timezone '
	find /dev/disk/by-id/usb-* | grep -q 'usb' && MENU2+='W "HDD Poweroff" '
	if pacman -Q ffmpeg >/dev/null 2>&1; then
        { [[ $(pacman -Q ffmpeg) != 'ffmpeg 2:5.1.2-12' ]] || [[ -d '/opt/RoonServer' ]]; } && MENU2+='F FFmpeg '
	fi
fi
[ -f /root/.advence ] && MENU2+='0 "Basic config" ' || MENU2+='1 "Advence config" '
uname -r | grep -q D && MENU2='X Desktop C "CPU frequency" O Server T Timezone '

exec='dialog --stdout --title "'$ipaddr'  '$temp'" --menu "'$HOSTNAME'.local  Config" 7 0 0 '$MENU'K Kernel M "Partition mount" '$MENU2

options=$(eval $exec) || exit 1; clear
case $options in
	0)
        rm /root/.advence; /usr/bin/config
        ;;
	1)
        touch /root/.advence; /usr/bin/config
        ;;
    A)
        /usr/bin/shairport-cfg.sh $KVER
        ;;
    B)
        /usr/bin/smb-cfg.sh $KVER
        ;;
    C)
        /usr/bin/cpu-cfg.sh $KVER
        ;;
    D)
        /usr/bin/mpd-cfg.sh $KVER
        ;;
    E)
        /usr/bin/ether-cfg.sh $KVER
        ;;
    F)
        pacman -Q ffmpeg | grep -q '\-12' && ff=on || ff=off
        ffen=$(dialog --stdout \
            --title "ArchQ $KVER   $temp" \
            --checklist "Use ArchQ FFmpeg" 7 0 0 \
            E Enable $ff ) || exit 1; clear
        if [ $ffen == 'E' ]; then
            wget -qP /root https://raw.githubusercontent.com/sam0402/ArchQ/main/pkg/ffmpeg-2%3A5.1.2-12-x86_64.pkg.tar.zst
            pacman -U --noconfirm /root/ffmpeg-2:5.1.2-12-x86_64.pkg.tar.zst
        else
            pacman -S --noconfirm ffmpeg
        fi
        ;;
    G)
        if awk '/^HugePages_Total:/ {exit !($2 >= 512)}' /proc/meminfo; then
            /usr/bin/datacache-cfg.sh "$KVER" hugepages
        else
            /usr/bin/datacache-cfg.sh "$KVER" datacache
        fi
        ;;
    H)
        # pacman -Sy --noconfirm archlinux-keyring
        # pacman -Scc --noconfirm
        # pacman -Syy --noconfirm
        # pacman -Syu --noconfirm
        ;;
    I)
        /usr/bin/srvmode-cfg.sh $KVER
        ;;
    J)
        /usr/bin/sync_backup-cfg.sh $KVER
        ;;
    K)
        /usr/bin/kernel-cfg.sh $KVER
        ;;
    M)
        cd ~; /usr/bin/partimnt-cfg.sh $KVER; cd - >/dev/null 2>&1
        ;;
    N)
        /usr/bin/nfs-cfg.sh $KVER
        ;;
    O)
        /usr/bin/server-cfg.sh $KVER
        ;;
    P)
        /usr/bin/player-cfg.sh $KVER
        ;;
    R)
        /usr/bin/abcde-cfg.sh $KVER
        ;;
    S)
        [[ $PCMSQZ == "Pcmrecv" ]] && /usr/bin/sqzlite-cfg.sh Pcmrecv $KVER || /usr/bin/sqzlite-cfg.sh Squeezelite $KVER
        ;;
    T)
        /usr/bin/timezone.sh $KVER
        ;;
    U)
        curl -L https://raw.githubusercontent.com/sam0402/ArchQ/main/config/update_scpt.sh >/usr/bin/update_scpt.sh
        chmod +x /usr/bin/update_scpt.sh
        /usr/bin/update_scpt.sh
        echo $gitupd >/root/.update
        ;;
    V)
        /usr/bin/nfserver-cfg.sh $KVER
        ;;
    W)
        /usr/bin/hddpower-cfg.sh $KVER
        ;;
    X)
        /usr/bin/desktop-cfg.sh $KVER
        ;;
    Y)
        cd ~; /usr/bin/bcache-cfg.sh $KVER; cd - >/dev/null 2>&1
        ;;
    Z)
        /usr/bin/zerowipe.sh $KVER
        ;;
esac
