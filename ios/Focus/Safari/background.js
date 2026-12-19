// The manifest is the only host list. No tab enumeration, history or URL storage.
const runtime = browser.runtime;
const allowed = new Set(runtime.getManifest().content_scripts[0].matches);
const ticket = /^castlefocus:\/\/watch\?ticket=[0-9A-Fa-f]{8}-(?:[0-9A-Fa-f]{4}-){3}[0-9A-Fa-f]{12}$/;
const inactive = { active: false };

runtime.onMessage.addListener((request, sender, reply) => {
  try {
    const source = new URL(sender.origin || sender.url);
    if (sender.frameId !== 0 || (sender.id && sender.id !== runtime.id) ||
        request?.kind !== "check" || typeof request.host !== "string" ||
        source.protocol !== "https:" || !allowed.has(source.origin + "/*") ||
        source.origin !== "https://" + request.host) {
      reply(inactive);
      return;
    }
    // Safari routes native messages exclusively to the containing app's extension.
    runtime.sendNativeMessage("com.jamesgui.castleam", { kind: "check", host: request.host }, result => {
      if (runtime.lastError || result?.active !== true || typeof result.resume !== "boolean" ||
          typeof result.url !== "string" || !ticket.test(result.url)) {
        reply(inactive);
      } else {
        reply({ active: true, resume: result.resume, url: result.url });
      }
    });
    return true;
  } catch {
    reply(inactive);
  }
});
