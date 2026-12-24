const ORIGIN = 'https://diet-diary.shaojiang3199.workers.dev';

// EdgeOne 同源反向代理：浏览器只连 EdgeOne，API/照片由边缘函数转发到现有 Worker。
// 保留 method/query/body/Cookie/Set-Cookie；不缓存任何动态响应。
export async function proxy(context) {
  const req = context.request;
  const incoming = new URL(req.url);
  const target = new URL(incoming.pathname + incoming.search, ORIGIN);

  const headers = new Headers(req.headers);
  headers.delete('host');
  headers.delete('content-length');
  // 同源代理不需要把浏览器 Origin 带给 Worker，避免触发跨域分支。
  headers.delete('origin');
  headers.set('x-rainy-edgeone-proxy', '1');

  const init = {
    method: req.method,
    headers,
    redirect: 'manual',
  };
  if (req.method !== 'GET' && req.method !== 'HEAD') {
    init.body = req.body;
    // Node/undici 本地测试需要；EdgeOne Web 运行时忽略未知字段。
    init.duplex = 'half';
  }

  let upstream;
  try {
    upstream = await fetch(target, init);
  } catch (_) {
    return new Response(JSON.stringify({ error: '网络有点慢，再试一次' }), {
      status: 502,
      headers: { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store' },
    });
  }

  const outHeaders = new Headers(upstream.headers);
  outHeaders.delete('content-encoding');
  outHeaders.delete('content-length');
  outHeaders.delete('transfer-encoding');
  outHeaders.set('cache-control', 'no-store');

  // Headers 可能合并多个 Set-Cookie；优先用 getSetCookie 逐条保留。
  const setCookies = typeof upstream.headers.getSetCookie === 'function'
    ? upstream.headers.getSetCookie()
    : [];
  if (setCookies.length) {
    outHeaders.delete('set-cookie');
    for (const cookie of setCookies) outHeaders.append('set-cookie', cookie);
  }

  return new Response(upstream.body, {
    status: upstream.status,
    statusText: upstream.statusText,
    headers: outHeaders,
  });
}

export function onRequest(context) {
  return proxy(context);
}
