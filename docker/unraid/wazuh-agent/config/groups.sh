#!/bin/bash
# The v5 image has no variable for enrollment groups. Runs before the agent
# starts, so the first enrollment already asks for them.
conf=/var/ossec/etc/ossec.conf
grep -q '<groups>default,unraid<' "$conf" ||
  sed -i 's#^\( *\)<agent_name>.*</agent_name>#&\n\1<groups>default,unraid</groups>#' "$conf"
