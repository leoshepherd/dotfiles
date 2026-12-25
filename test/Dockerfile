# Tests install.sh on a bare Arch system. See test/run.sh.

# Nothing but Arch, sudo and a user
FROM archlinux:latest AS bare
RUN pacman -Syu --noconfirm --needed sudo \
    && useradd -m -G wheel tester \
    && echo 'tester:tester' | chpasswd \
    && echo '%wheel ALL=(ALL:ALL) NOPASSWD: ALL' > /etc/sudoers.d/wheel \
    && systemd-machine-id-setup
USER tester
WORKDIR /home/tester
COPY --chown=tester:tester install.sh bailias.sh .tmux.conf dotfiles/
COPY --chown=tester:tester .config dotfiles/.config
COPY --chown=tester:tester prompt dotfiles/prompt
COPY --chown=tester:tester pear dotfiles/pear

# What install.sh makes of it
FROM bare AS installed
RUN dotfiles/install.sh -y

# A desktop to look at over RDP. Added last, so that nothing in here can hide a
# dependency that install.sh forgot.
#
# Hyprland can't serve RDP itself or run inside Weston, which does, so labwc
# sits in between: Weston (RDP) > labwc > Hyprland.
FROM installed AS rdp
RUN sudo pacman -S --noconfirm --needed weston freerdp labwc openssl dbus foot \
    && sudo setcap -r /usr/bin/labwc \
    && mkdir Pictures && ln -s /usr/share/hypr Pictures/Wallpapers
COPY --chown=tester:tester test dotfiles/test
EXPOSE 3389
CMD ["dotfiles/test/rdp-session.sh"]
