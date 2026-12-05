// Only email accounts with a valid, unique username. Nakama stores the password hashes.

function beforeAuthenticateEmail(ctx: nkruntime.Context, logger: nkruntime.Logger, nk: nkruntime.Nakama,
        data: nkruntime.AuthenticateEmailRequest): nkruntime.AuthenticateEmailRequest {
    // An omitted "create" means true, so only an explicit false is a plain login.
    if (data.create !== false && !USERNAME_PATTERN.test(data.username || "")) {
        throw {
            message: "Username must be 3-16 characters: a-z, 0-9 or underscore.",
            code: 3, // INVALID_ARGUMENT
        } as nkruntime.Error;
    }
    // Login is by email only; a username would let Nakama look accounts up by name.
    if (data.create === false && (!data.account || !data.account.email)) {
        throw { message: "Email is required.", code: 3 } as nkruntime.Error;
    }
    return data;
}

function rejectOtherLogin(ctx: nkruntime.Context, logger: nkruntime.Logger, nk: nkruntime.Nakama,
        data: any): any {
    throw { message: "Only email sign-in is enabled.", code: 7 /* PERMISSION_DENIED */ } as nkruntime.Error;
}

// Names are fixed after registration so nobody can impersonate another player.
function rejectAccountUpdate(ctx: nkruntime.Context, logger: nkruntime.Logger, nk: nkruntime.Nakama,
        data: any): any {
    throw { message: "Account changes are disabled.", code: 7 } as nkruntime.Error;
}
