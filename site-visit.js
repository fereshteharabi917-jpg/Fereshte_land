// Counts page views across the public Fereshte Land storefront.
(function () {
  try {
    if (!window.supabase || !window.SUPABASE_URL || !window.SUPABASE_PUBLISHABLE_KEY) return;
    var client = window.supabase.createClient(window.SUPABASE_URL, window.SUPABASE_PUBLISHABLE_KEY);
    client.rpc('increment_site_visit').then(function (result) {
      if (result && result.error) console.warn('Site visit counter is not ready yet:', result.error.message);
    }).catch(function (error) {
      console.warn('Site visit counter is not ready yet:', error);
    });
  } catch (error) {
    console.warn('Site visit counter could not start:', error);
  }
})();
