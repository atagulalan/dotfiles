#!/bin/bash
GADGET_IF="enp10s0u3"; WAN_IF="eno1"; SUBNET="10.42.0.0/24"
iptables -C DOCKER-USER -i "$GADGET_IF" -o "$WAN_IF" -j ACCEPT 2>/dev/null || \
  iptables -I DOCKER-USER -i "$GADGET_IF" -o "$WAN_IF" -j ACCEPT
iptables -C DOCKER-USER -i "$WAN_IF" -o "$GADGET_IF" -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT 2>/dev/null || \
  iptables -I DOCKER-USER -i "$WAN_IF" -o "$GADGET_IF" -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
iptables -t nat -C POSTROUTING -s "$SUBNET" -o "$WAN_IF" -j MASQUERADE 2>/dev/null || \
  iptables -t nat -A POSTROUTING -s "$SUBNET" -o "$WAN_IF" -j MASQUERADE
iptables -t mangle -C FORWARD -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --set-mss 1452 2>/dev/null || \
  iptables -t mangle -A FORWARD -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --set-mss 1452
