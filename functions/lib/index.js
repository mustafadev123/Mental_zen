"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.ping = void 0;
const app_1 = require("firebase-admin/app");
const auth_1 = require("firebase-admin/auth");
const https_1 = require("firebase-functions/v2/https");
(0, app_1.initializeApp)();
/**
 * A real, authenticated readiness check for emulator and deployment
 * verification. It performs no reads or writes of private wellness data.
 */
exports.ping = (0, https_1.onCall)(async (request) => {
    if (!request.auth) {
        throw new https_1.HttpsError("unauthenticated", "Authentication is required.");
    }
    await (0, auth_1.getAuth)().getUser(request.auth.uid);
    return { ok: true };
});
