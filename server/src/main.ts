// Entry point. Nakama requires handlers to be named top-level functions.
function InitModule(ctx: nkruntime.Context, logger: nkruntime.Logger, nk: nkruntime.Nakama,
        initializer: nkruntime.Initializer): void {
    initializer.registerMatch(MATCH_NAME, {
        matchInit: matchInit,
        matchJoinAttempt: matchJoinAttempt,
        matchJoin: matchJoin,
        matchLeave: matchLeave,
        matchLoop: matchLoop,
        matchTerminate: matchTerminate,
        matchSignal: matchSignal,
    });
    initializer.registerRpc("find_match", rpcFindMatch);
    initializer.registerBeforeAuthenticateEmail(beforeAuthenticateEmail);
    initializer.registerBeforeAuthenticateDevice(rejectOtherLogin);
    initializer.registerBeforeAuthenticateCustom(rejectOtherLogin);
    initializer.registerBeforeUpdateAccount(rejectAccountUpdate);
    logger.info("World module loaded, max players per match: %d", maxPlayersFrom(ctx.env));
}
