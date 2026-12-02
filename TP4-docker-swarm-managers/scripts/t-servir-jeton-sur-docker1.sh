# À lancer sur DOCKER1 : sert UNE fois le jeton manager à DOCKER4 (.6) et DOCKER5 (.7), sans jamais l'afficher.
. /mnt/lib.sh
export T=$(docker swarm join-token manager -q)
[ -n "$T" ] || { echo "jeton introuvable"; exit 1; }
echo "jeton lu (non affiché) - en attente de 192.168.100.6 et .7 (3 min max)"
perl -MIO::Socket::INET -e '
$SIG{ALRM}=sub{print "délai dépassé\n"; exit 1}; alarm 180;
$s=IO::Socket::INET->new(Listen=>5,LocalAddr=>"192.168.100.3",LocalPort=>9999,ReuseAddr=>1) or die "listen: $!";
%vu=(); $|=1;
while(keys(%vu)<2 and $c=$s->accept){
  $p=$c->peerhost;
  if($p=~/^192\.168\.100\.[67]$/ and !$vu{$p}){ print $c "$ENV{T}\n"; $vu{$p}=1; print "jeton servi à $p\n"; }
  close $c;
}'
unset T
echo "listener terminé"
