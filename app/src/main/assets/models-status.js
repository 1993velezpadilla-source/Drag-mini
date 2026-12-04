(() => {
  if (typeof window.models3DH !== "function") return {status:"not-installed",count:0};
  try {
    const models = window.models3DH();
    return {status:Array.isArray(models)?"ok":"unexpected-result",count:Array.isArray(models)?models.length:0};
  } catch (error) { return {status:"error",count:0}; }
})()