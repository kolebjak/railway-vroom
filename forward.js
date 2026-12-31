// Minimal TCP forwarder: `node forward.js <listen port> <target port>`.
// Node binds `::` dual-stack by default, so this answers IPv4 and IPv6 alike.
const net = require('net');

const [listenPort, targetPort] = process.argv.slice(2).map(Number);

const server = net.createServer(client => {
  const upstream = net.connect(targetPort, '127.0.0.1');
  client.on('error', () => upstream.destroy());
  upstream.on('error', () => client.destroy());
  client.on('close', () => upstream.destroy());
  upstream.on('close', () => client.destroy());
  client.pipe(upstream);
  upstream.pipe(client);
});

server.listen(listenPort);
