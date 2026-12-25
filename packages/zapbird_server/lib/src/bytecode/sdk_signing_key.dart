/// The public key that signs the list of downloadable SDKs. Fill it in once with
/// the public half of the publisher's key (see tooling/publish_sdk.py), so every
/// copy of zapbird can check the list. While it is empty, only a download with
/// a checksum given by hand is accepted.
const sdkPublicKeyPem = '''-----BEGIN PUBLIC KEY-----
MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAEmH+4VivN9DKmXV4oFvDDZpxDDcPx
gIzy7k+0gH8ALu/qPGUWQ0IpIQ/atkSXGZTDc3oCWfs9SQkjjFLPrWRqgQ==
-----END PUBLIC KEY-----''';

/// More keys that are trusted to sign the list, for a publisher who loses or
/// retires the main one. Make a second key pair now (see tooling/publish_sdk.py),
/// keep it somewhere else, and put its public half here before the key is needed:
/// copies of zapbird that were released without it cannot be told about it later.
const sdkBackupPublicKeysPem = <String>[];

/// Where the signed list of downloadable SDKs is published. `zapbird sdk
/// install` uses it unless --index or ZAPBIRD_SDK_INDEX says otherwise.
const defaultSdkIndexUrl = 'https://get.zapbird.dev/sdk/index.json';
