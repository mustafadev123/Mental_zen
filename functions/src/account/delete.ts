import type {Firestore} from "firebase-admin/firestore";

/** The Auth side of deletion, so tests can fake it. */
export interface AccountAuth {
  deleteUser(uid: string): Promise<void>;
}

export interface DeleteResult {
  /** False when the Auth user was already gone (a retried deletion). */
  authDeleted: boolean;
}

/**
 * "Delete all my data": every document under users/{uid} (each
 * subcollection, then the profile), then the Auth user. Idempotent: after a
 * partial failure, running it again finishes the job without errors.
 * There is no Cloud Storage in this project, so no files to remove.
 */
export async function deleteAccount(
  db: Firestore,
  auth: AccountAuth,
  uid: string,
): Promise<DeleteResult> {
  if (!/^[A-Za-z0-9_-]{1,128}$/.test(uid)) {
    throw new Error("Invalid uid.");
  }
  // Deletes the document and all subcollections, even when the profile
  // document itself is already gone.
  await db.recursiveDelete(db.doc(`users/${uid}`));
  try {
    await auth.deleteUser(uid);
    return {authDeleted: true};
  } catch (error) {
    if ((error as {code?: string}).code === "auth/user-not-found") {
      return {authDeleted: false};
    }
    throw error;
  }
}
