import dns from 'dns';

dns.lookup('mailer.melonion.me', { all: true }, (err, addresses) => {
  console.log(addresses);
});
