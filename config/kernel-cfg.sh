#!/bin/bash

config='/etc/fstab'
grub_cfg='/boot/grub/grub.cfg'
grub_def='/etc/default/grub'

c_blue_b=$'\e[1;38;5;27m'
c_gray=$'\e[m'
cpus=$(getconf _NPROCESSORS_ONLN)
iso_1st=$((cpus - 1))
iso_2nd=$((iso_1st - 1))
isocpu="isolcpus=$iso_1st rcu_nocbs=$iso_1st "

# pacman -Q ramroot >/dev/null 2>&1 || ramroot='R Ramroot'
pacman -Q xf86-video-fbdev >/dev/null 2>&1 || systemctl is-active --quiet squeezelite || systemctl is-active --quiet pcmrecv && menu2='T TinyALSA ' || alsa='A ALSAlib '
grep -q Hugetlb /proc/meminfo && menu2+='H HugePages '

WK=$(dialog --stdout --title "ArchQ $1" \
            --menu "Select an action:" 7 0 0 B Boot I Install M Remove F Frequency E 'EVL Gravity' $menu2) || exit 1; clear

mkgrub(){
    if lsblk -pln -o name,partlabel | grep -q Microsoft; then
        part_boot=$(lsblk -pln -o name,parttypename | grep EFI | awk 'NR==1 {print $1}')
        mount "$part_boot" /mnt
        sleep 2
        os-prober | grep -q Windows || umount /mnt
    fi
    grub-mkconfig -o $grub_cfg
    pacman -Q ramroot >/dev/null 2>&1 && sed -i 's/fallback/ramroot/g' $grub_cfg
}

case $WK in
    I)
        exec='dialog --stdout --title "ArchQ '$1'" --menu "Select an item to install" 7 0 0 '
        while read line; do
            ver=$(echo $line | awk -F: '{print $1}')
            info=$(echo $line | awk -F: '{print $2}')
            exec+=$ver' '\"$info\"' '
        done <<< "$(curl -sL https://raw.githubusercontent.com/sam0402/ArchQ/main/kernel/kver)"

        options=$(eval $exec) || exit 1; clear
        if [ -n "$options" ]; then
            echo -e "${c_blue_b}Install kernel ${options}...${c_gray}"
            wget -P /tmp https://raw.githubusercontent.com/sam0402/ArchQ/main/kernel/linux-${options}-x86_64.pkg.tar.zst
            pacman -U --noconfirm /tmp/linux-${options}-x86_64.pkg.tar.zst
        fi
        pacman -Q ramroot >/dev/null 2>&1 && ramroot -E
        rm /boot/*-fallback.img
        mkgrub
        ;;
    P)
        exec='dialog --stdout --title "ArchQ @P5801x '$1'" --menu "Select an item to install" 7 0 0 '
        while read line; do
            ver=$(echo $line | awk -F: '{print $1}')
            info=$(echo $line | awk -F: '{print $2}')
            exec+=$ver' '\"$info\"' '
        done <<< "$(curl -sL https://raw.githubusercontent.com/sam0402/ArchQ/main/i5801/kver)"
        pacman -Q alsa-lib | grep -q '\-3' && ! pacman -Q xf86-video-fbdev >/dev/null 2>&1 && exec+='ALSA-lib @P5801x '
        options=$(eval $exec) || exit 1; clear
        if [ -n "$options" ]; then
            echo -e "${c_blue_b}Install kernel ${options} @P5801x ...${c_gray}"
            wget -P /tmp https://raw.githubusercontent.com/sam0402/ArchQ/main/i5801/linux-${options}-x86_64.pkg.tar.zst
            pacman -U --noconfirm /tmp/linux-${options}-x86_64.pkg.tar.zst
        fi
        rm /boot/*-fallback.img
        mkgrub
        ;;
    M)
        while read line; do
            menu+="$line "
        done <<< "$(pacman -Q | grep linux-[DQ] | grep -v headers)"
        options=$(dialog --stdout \
                --title "ArchQ $1" \
                --menu "Select a kernel to remove" 7 0 0 $menu) || exit 1; clear
        echo -e "${c_blue_b}Remove kernel ${options}...${c_gray}"
        pacman -R ${options}
        mkgrub
        ;;
    B)
        grub_def='/etc/default/grub'; n=0; klist=()
        grep -q '#GRUB_DISABLE_SUBMENU' $grub_def && sed -i 's/^#\?GRUB_DISABLE_SUBMENU=.*$/GRUB_DISABLE_SUBMENU=y/' $grub_def

        bootlist='dialog --stdout --title "ArchQ $1" --menu "Select default boot" 7 0 0 '
        while read line; do
            if ! echo "$line" | grep -q 'fallback'; then
                bootlist+=$n' '\"$line\"' '
                klist[$n]="$line"
            fi
            ((n++))
        done <<< "$(grep 'menuentry ' $grub_cfg | cut -d "'" -f2 | sed '$d;s/Arch Linux, with Linux //;s/ initramfs//'|cut -d' ' -f1-2)"
        bootlist+='S "Save Default"'
        options=$(eval $bootlist) || exit 1; clear

        if [[ "${klist[$options]}" =~ [Qq]rip ]]; then
            cmdline=$(grep -E "^[[:space:]]*GRUB_CMDLINE_LINUX=" "$grub_def" | tail -n 1)
            cmdline="${cmdline#*\"}"
            cmdline="${cmdline%\"}"
            cmdline=$(echo "$cmdline" | sed -E "s/(^|[[:space:]]+)isolcpus=$iso_1st(,$iso_2nd)?([[:space:]]+|$)/ /g; s/(^|[[:space:]]+)rcu_nocbs=$iso_1st(,$iso_2nd)?([[:space:]]+|$)/ /g; s/^[[:space:]]+//; s/[[:space:]]+$//; s/[[:space:]]+/ /g")
            sed -i "s|^[[:space:]]*GRUB_CMDLINE_LINUX=.*$|GRUB_CMDLINE_LINUX=\"$cmdline\"|" "$grub_def"

            cmdline_def=$(grep -E "^[[:space:]]*GRUB_CMDLINE_LINUX_DEFAULT=" "$grub_def" | tail -n 1)
            cmdline_def="${cmdline_def#*\"}"
            cmdline_def="${cmdline_def%\"}"
            if echo "$cmdline_def" | grep -qE "isolcpus=$iso_1st|rcu_nocbs=$iso_1st"; then
                cmdline_def=$(echo "$cmdline_def" | sed -E "s/(^|[[:space:]]+)isolcpus=$iso_1st(,$iso_2nd)?([[:space:]]+|$)/ /g; s/(^|[[:space:]]+)rcu_nocbs=$iso_1st(,$iso_2nd)?([[:space:]]+|$)/ /g; s/^[[:space:]]+//; s/[[:space:]]+$//; s/[[:space:]]+/ /g")
                sed -i "s|^[[:space:]]*GRUB_CMDLINE_LINUX_DEFAULT=.*$|GRUB_CMDLINE_LINUX_DEFAULT=\"$cmdline_def\"|" "$grub_def"
            fi
        elif [ "$options" != 'S' ]; then
            if pacman -Q lyrionmusicserver >/dev/null 2>&1 || pacman -Q squeezelite >/dev/null 2>&1 ; then
                cmdline=$(grep -E "^[[:space:]]*GRUB_CMDLINE_LINUX=" "$grub_def" | tail -n 1)
                cmdline="${cmdline#*\"}"
                cmdline="${cmdline%\"}"
                if ! echo "$cmdline" | grep -q "isolcpus="; then
                    cmdline="${cmdline:+$cmdline }${isocpu}"
                    cmdline=$(echo "$cmdline" | sed -E "s/^[[:space:]]+//; s/[[:space:]]+$//; s/[[:space:]]+/ /g")
                    sed -i "s|^[[:space:]]*GRUB_CMDLINE_LINUX=.*$|GRUB_CMDLINE_LINUX=\"$cmdline\"|" "$grub_def"
                fi
            fi
        fi

        sed -i 's/^#\?GRUB_DEFAULT=.*$/GRUB_DEFAULT='"$options"'/' $grub_def
        [ $options = 'S' ] && sed -i 's/^#\?GRUB_SAVEDEFAULT=.*$/GRUB_SAVEDEFAULT=true/' $grub_def
        mkgrub
        ;;
    R)
        wget -qP /tmp https://raw.githubusercontent.com/sam0402/ArchQ/main/pkg/ramroot-2.0.2-2-x86_64.pkg.tar.zst
        pacman -U --noconfirm /tmp/ramroot-2.0.2-2-x86_64.pkg.tar.zst
        pacman -Scc --noconfirm >/dev/null 2>&1
        mkgrub
        ;;
    F)
        # dialog --stdout --title "ArchQ $1" --infobox "\n\n    Wait for 10 seconds..." 7 35[]
        l1=$(cat /proc/interrupts | grep tick); sleep 10; l2=$(cat /proc/interrupts | grep tick)
        count='\n'
        for (( i=2; i<=$cpus+1; i++ ))
        do
            t1=$(echo $l1 | grep tick | cut -d ' ' -f $i)
            t2=$(echo $l2 | grep tick | cut -d ' ' -f $i)
            count+="Core$((i - 2)): "
            [ -f /usr/bin/python ] && count+=$(python -c "print(round(($t2-$t1)/10000.0,1))")'\n' \
                                || count+="$((t2 / 10000 - t1 / 10000))\n"
        done
        dialog --stdout --title "ArchQ $1" --msgbox "\nKernel frequency: $count" $((cpus + 6)) 35; clear
        ;;
    A)
        declare -A a_name=([11]=Halo [15]=Soft [21]=Analytical [25]=Dynamic)
        inst_ver=$(pacman -Q alsa-lib | awk -F '-' '{print $3}')

        op=$(dialog --stdout --no-tags \
            --title "ALSA-lib ${a_name[$inst_ver]}" \
            --menu "Select version:" 7 0 0 \
            11 "${a_name[11]}" 15 "${a_name[15]}" \
            21 "${a_name[21]}" 25 "${a_name[25]}") || exit 1
        clear

        pkg="alsa-lib-1.1.9-${op}-x86_64.pkg.tar.zst"
        echo -e "${c_blue_b}Install ALSA-lib ${a_name[$op]}...${c_gray}"
        wget -P /tmp "https://raw.githubusercontent.com/sam0402/ArchQ/main/pkg/$pkg"
        pacman -U --noconfirm "/tmp/$pkg"

        dialog --stdout --title "ALSA-lib $1" --yesno "The ${a_name[$op]} is up to date. \nReboot to take effect?" 0 0 && reboot || exit 0
        clear
        ;;
    T)
        declare -A t_name=([1]=Lively [2]=Mature)
        inst_ver=$(pacman -Q tinyalsa-evl | sed 's/.*\.\([^-]*\)-.*/\1/')

        op=$(dialog --stdout --no-tags \
            --title "TinyALSA ${t_name[$inst_ver]}" \
            --menu "Select version:" 7 0 0 \
            1 "${t_name[1]}" 2 "${t_name[2]}") || exit 1
        clear

        pkg="tinyalsa-evl-2.${op}-1-x86_64.pkg.tar.zst"
        echo -e "${c_blue_b}Install TinyALSA ${t_name[$op]}...${c_gray}"
        wget -P /tmp "https://raw.githubusercontent.com/sam0402/ArchQ/main/pkg/$pkg"
        pacman -U --noconfirm "/tmp/$pkg"

        if dialog --stdout --title "TinyALSA $1" \
            --yesno "The ${t_name[$op]} is up to date.\nRestart audio services to take effect?" 0 0; then

            systemctl is-active --quiet pcmrecv &&
                systemctl restart pcmrecv

            systemctl is-active --quiet squeezelite &&
                systemctl restart squeezelite
        fi
        clear
        ;;
    H)
        grub_cmdline=$(sed -n "s/^[[:space:]]*GRUB_CMDLINE_LINUX=[\"']\(.*\)[\"'][[:space:]]*$/\1/p" "$grub_def" | tail -n 1)
        hugepages=1024

        while true; do
            hugepages=$(dialog --stdout --title "ArchQ HugePages $1" \
                --inputbox "Number of pages:" 7 0 "$hugepages") || exit 1
            [[ $hugepages =~ ^[0-9]+$ ]] && break
            dialog --stdout --title "ArchQ HugePages $1" \
                --msgbox "Please enter a non-negative integer." 7 0
        done
        clear

        grub_cmdline=$(printf '%s\n' "$grub_cmdline" | sed -E 's/(^|[[:space:]])hugepages=[^[:space:]]*/ /g;s/^[[:space:]]+//;s/[[:space:]]+$//')
        grub_cmdline="${grub_cmdline:+$grub_cmdline }hugepages=$hugepages"
        if grep -q '^[[:space:]]*GRUB_CMDLINE_LINUX=' "$grub_def"; then
            grub_replacement=$(printf '%s\n' "$grub_cmdline" | sed 's/[\\&|]/\\&/g')
            sed -i "s|^[[:space:]]*GRUB_CMDLINE_LINUX=.*$|GRUB_CMDLINE_LINUX=\"$grub_replacement\"|" "$grub_def" || exit 1
        else
            printf '\nGRUB_CMDLINE_LINUX="%s"\n' "$grub_cmdline" >> "$grub_def" || exit 1
        fi
        mkgrub
        clear
        sysctl -w vm.nr_hugepages=$hugepages
        ;;
    E)
        gravity_file='/sys/devices/virtual/clock/monotonic/gravity'
        service_file='/usr/lib/systemd/system/evl-gravity.service'
        [ ! -f "$service_file" ] && curl -fsSL https://raw.githubusercontent.com/sam0402/ArchQ/main/pkg/evl-gravity.service >"$service_file"

        echo -e "${c_blue_b}Tuning EVL clock gravity, may take a while...${c_gray}"
        active=()
        for s in squeezelite.service pcmrecv.service; do
            if systemctl is-active --quiet "$s"; then active+=("$s"); systemctl stop "$s"; fi
        done
        latmus_out=$(latmus -t -c "$(( $(getconf _NPROCESSORS_ONLN) - 1 ))")
        ret=$?
        ((${#active[@]})) && systemctl start "${active[@]}"

        if [ "$ret" -ne 0 ]; then
            dialog --stdout --title "ArchQ $1" --msgbox "latmus tuning failed." 0 0
            clear
            exit 1
        fi

        irq=$(printf '%s\n' "$latmus_out" | grep -oE 'irq gravity\.\.\.[[:space:]]*[0-9]+[[:space:]]*ns' | grep -oE '[0-9]+' | tail -n 1)
        kernel=$(printf '%s\n' "$latmus_out" | grep -oE 'kernel gravity\.\.\.[[:space:]]*[0-9]+[[:space:]]*ns' | grep -oE '[0-9]+' | tail -n 1)
        user=$(printf '%s\n' "$latmus_out" | grep -oE 'user gravity\.\.\.[[:space:]]*[0-9]+[[:space:]]*ns' | grep -oE '[0-9]+' | tail -n 1)
        if [ -z "$irq" ] || [ -z "$kernel" ] || [ -z "$user" ]; then
            dialog --stdout --title "ArchQ $1" --msgbox "Failed to parse latmus gravity values." 0 0
            clear
            exit 1
        fi
        gravity="${irq}i ${kernel}k ${user}u"

        if sed -i "/^ExecStart=/s|echo \"[^\"]*\"|echo \"${gravity}\"|" "$service_file" && \
            systemctl daemon-reload && \
            systemctl enable evl-gravity.service; then
            dialog --stdout --title "ArchQ $1" --msgbox "EVL Gravity: ${gravity}\nService enabled." 0 0
        else
            dialog --stdout --title "ArchQ $1" --msgbox "Failed to update or enable evl-gravity.service." 0 0
            clear
            exit 1
        fi
        clear
        ;;
esac
