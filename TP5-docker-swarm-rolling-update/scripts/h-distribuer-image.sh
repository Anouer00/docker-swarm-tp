. /mnt/lib.sh
r docker save votingapp_vote:2.0 -o /opt/tp5-votingapp/votingapp_vote_2.0.tar
r ls -lh /opt/tp5-votingapp/votingapp_vote_2.0.tar
for ip in 4 5 6 7; do r scp -q /opt/tp5-votingapp/votingapp_vote_2.0.tar root@192.168.100.$ip:/opt/; done
for ip in 4 5 6 7; do r ssh root@192.168.100.$ip "docker load -i /opt/votingapp_vote_2.0.tar"; done
