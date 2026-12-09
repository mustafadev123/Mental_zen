import {initializeApp} from "firebase-admin/app";
import {getAuth} from "firebase-admin/auth";
import {onCall, HttpsError} from "firebase-functions/v2/https";

initializeApp();

/**
 * A real, authenticated readiness check for emulator and deployment
 * verification. It performs no reads or writes of private wellness data.
 */
export const ping = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "Authentication is required.");
  }

  await getAuth().getUser(request.auth.uid);
  return {ok: true};
});
