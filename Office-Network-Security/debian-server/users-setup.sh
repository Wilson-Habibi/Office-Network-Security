#!/bin/bash
# Departments, users and folders (run on the Debian server).
# Folder mode 2770: only the department group can read/write; setgid keeps the group on new files.
# Passwords are NOT stored here. Set them one by one:  sudo passwd IT01
set -e
for g in it support finance; do
  sudo groupadd "$g"
  sudo mkdir "/srv/$g"
  sudo chown "root:$g" "/srv/$g"
  sudo chmod 2770 "/srv/$g"
done

for i in 01 02 03 04; do
  sudo useradd -m -s /bin/bash -g it      "IT$i"
  sudo useradd -m -s /bin/bash -g support "Support$i"
  sudo useradd -m -s /bin/bash -g finance "Finance$i"
done
