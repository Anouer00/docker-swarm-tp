. /mnt/lib.sh
F=/opt/tp5-votingapp/source/vote/templates/index.html
grep -q 'VERSION 2.0' $F || perl -0pi -e 's{(<div id="content-container-center">)}{$1\n  <div style="background-color: #1f6feb; color: white; padding: 10px; margin-bottom: 15px; border-radius: 5px; font-weight: bold;">VERSION 2.0 – TP5 | Rolling Update Docker Swarm</div>}' $F
r grep -n -A 2 -B 1 "VERSION 2.0" $F
r cat /opt/tp5-votingapp/source/vote/Dockerfile
