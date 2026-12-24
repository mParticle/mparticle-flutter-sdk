import Flutter
import UIKit
import mParticle_Apple_SDK
import RoktContracts

public class MparticleFlutterSdkPlugin: NSObject, FlutterPlugin {

  // The published package version; scripts/bump-version.sh writes it at release.
  static let wrapperSdkVersion = "2.3.3"
  fileprivate static let VIEW_CALL_DELEGATE = "rokt_sdk.rokt.com/rokt_layout"
  private static let ROKT_METHODS: Set<String> = ["roktSubscribeToEvents", "roktSelectPlacements", "roktSelectShoppableAds", "roktPurchaseFinalized"]
  private static let reportWrapperRouteSelector = NSSelectorFromString(
    "mp_reportWrapperRoute:routeKey:attributes:hostController:"
  )
  private static let selectPlacementsForWrapperRouteSelector = NSSelectorFromString(
    "mp_selectPlacements:attributes:embeddedViews:config:onEvent:routeKey:"
  )
  private static let registrarViewControllerSelector = NSSelectorFromString("viewController")
  private static let sharedApplicationSelector = NSSelectorFromString("sharedApplication")
  private typealias SharedApplicationIMP = @convention(c) (AnyClass, Selector) -> UIApplication?
  private typealias ReportWrapperRouteIMP = @convention(c) (
    AnyObject,
    Selector,
    NSString?,
    NSString?,
    NSDictionary?,
    UIViewController
  ) -> Void
  private typealias SelectPlacementsForWrapperRouteIMP = @convention(c) (
    AnyObject,
    Selector,
    NSString,
    NSDictionary,
    NSDictionary,
    RoktConfig?,
    @escaping @convention(block) (RoktEvent) -> Void,
    NSString
  ) -> Void
  private struct WrapperRouteArgs {
    let screenName: String
    let routeKey: String?
    let attributes: [String: String]?
  }
  private static let wrapperRouteMutatingMethods: Set<String> = [
    "reportWrapperRoute",
    "clearWrapperRoute",
    "replayPendingWrapperRoute",
    "logScreenEvent",
    "setOptOut",
    "setATTStatus",
    "addGDPRConsentState",
    "removeGDPRConsentState",
    "addCCPAConsentState",
    "removeCCPAConsentState",
  ]
  private static var loggedUnsupportedWrapperRouteSpi = false
  let roktLayoutFactory: RoktLayoutFactory
  let channel: FlutterMethodChannel
  let registrar: FlutterPluginRegistrar
  private let messenger: FlutterBinaryMessenger
  private let roktEventHandler: RoktEventHandler
  private var pendingWrapperRoute: WrapperRouteArgs?

  init(messenger: FlutterBinaryMessenger, registrar: FlutterPluginRegistrar) {
    self.roktLayoutFactory = RoktLayoutFactory(messenger: messenger)
    self.registrar = registrar
    self.messenger = messenger
    self.channel = FlutterMethodChannel(name: "mparticle_flutter_sdk", binaryMessenger: messenger)
    self.roktEventHandler = RoktEventHandler(messenger: messenger)
  }

  public static func register(with registrar: FlutterPluginRegistrar) {
    _ = warnIfSDKLoadedTwice
    let instance = MparticleFlutterSdkPlugin(messenger: registrar.messenger(), registrar: registrar)
    registrar.addMethodCallDelegate(instance, channel: instance.channel)
    registrar.register(instance.roktLayoutFactory, withId: MparticleFlutterSdkPlugin.VIEW_CALL_DELEGATE)
  }

  // Getting the SDK from both CocoaPods and Swift Package Manager links a second copy. That builds
  // cleanly, then kits register with one copy while the app talks to the other. Runs once.
  private static let warnIfSDKLoadedTwice: Void = {
    let duplicates = imageCounts(forClassNames: ["MParticle", "RoktEmbeddedView", "MPKitRokt"])
      .filter { $0.value > 1 }
      .map { "\($0.key) x\($0.value)" }
      .sorted()
    if !duplicates.isEmpty {
      NSLog("[mParticle] The mParticle SDK is loaded more than once (%@). This happens when it comes from both CocoaPods and Swift Package Manager: remove the mParticle and Rokt pods from your Podfile. See the iOS section of the mparticle_flutter_sdk README.", duplicates.joined(separator: ", "))
    }
  }()

  private static func imageCounts(forClassNames names: [String]) -> [String: Int] {
    var counts = Dictionary(uniqueKeysWithValues: names.map { ($0, 0) })
    let bundlePath = Bundle.main.bundlePath
    var imageCount: UInt32 = 0
    let images = objc_copyImageNames(&imageCount)
    defer { free(images) }
    for i in 0..<Int(imageCount) where String(cString: images[i]).hasPrefix(bundlePath) {
      var classCount: UInt32 = 0
      guard let classes = objc_copyClassNamesForImage(images[i], &classCount) else { continue }
      defer { free(classes) }
      for j in 0..<Int(classCount) {
        let name = String(cString: classes[j])
        if let count = counts[name] { counts[name] = count + 1 }
      }
    }
    return counts
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    // Matches Android: Rokt calls fail clearly when the Rokt kit is not in the app.
    if MparticleFlutterSdkPlugin.ROKT_METHODS.contains(call.method) && NSClassFromString("MPKitRokt") == nil {
      result(FlutterError(code: "MparticleFlutterSdkPlugin", message: "Rokt is unavailable. Add the mParticle Rokt kit (mParticle-Rokt) to your iOS app.", details: nil))
      return
    }
    if Thread.isMainThread && !Self.wrapperRouteMutatingMethods.contains(call.method) {
      self.replayPendingWrapperRouteIfReady()
    }
    switch call.method {
    case "isInitialized":
        result(true)
    case "getAppName":
        result(Bundle.main.infoDictionary?[kCFBundleNameKey as String] as? String)
    case "getOptOut":
        result(MParticle.sharedInstance().optOut)
    case "isKitActive":
        if let callArguments = call.arguments as? [String: Any],
           let kitId = callArguments["kitId"] as? NSNumber {
            result(MParticle.sharedInstance().isKitActive(kitId))
        } else {
            print("Incorrect argument for \(call.method) iOS method")
            result(false)
        }
    case "logError":
        if let callArguments = call.arguments as? [String: Any],
           let eventName = callArguments["eventName"] as? String {
            let customAttributes = callArguments["customAttributes"] as? [String: Any]
            MParticle.sharedInstance().logError(eventName, eventInfo: customAttributes)
            result(true)
        } else {
            print("Incorrect argument for \(call.method) iOS method")
            result(false)
        }
    case "logEvent":
        if let callArguments = call.arguments as? [String: Any],
           let eventName = callArguments["eventName"] as? String,
           let rawEventType = callArguments["eventType"] as? NSNumber,
           let eventType = MPEventType(rawValue:UInt(truncating: rawEventType)),
           let event = MPEvent(name: eventName, type: eventType) {
            let customAttributes = callArguments["customAttributes"] as? [String: Any]
            event.customAttributes = customAttributes
            if let customFlags = callArguments["customFlags"] as? [String: String] {
                for (key, value) in customFlags {
                    event.addCustomFlag(value, withKey: key)
                }
            }
            if let shouldUploadEvent = callArguments["shouldUploadEvent"] as? Bool {
                event.shouldUploadEvent = shouldUploadEvent
            }
            MParticle.sharedInstance().logEvent(event)
            result(true)
        } else {
            print("Incorrect argument for \(call.method) iOS method")
            result(false)
        }
    case "logPushRegistration":
        if let callArguments = call.arguments as? [String: Any],
            let iosToken = callArguments["pushToken"] as? String,
            let iosTokenData = iosToken.data(using: .utf8) {
             MParticle.sharedInstance().pushNotificationToken = iosTokenData
             result(true)
        } else {
            print("Incorrect argument for \(call.method) iOS method")
            result(false)
        }
    case "logScreenEvent":
        if let callArguments = call.arguments as? [String: Any],
           let eventName = callArguments["eventName"] as? String,
           let type = MPEventType(rawValue:1),
           let event = MPEvent(name: eventName, type: type) {
            let customAttributes = callArguments["customAttributes"] as? [String: Any];
            event.customAttributes = customAttributes
            if let customFlags = callArguments["customFlags"] as? [String: String] {
                for (key, value) in customFlags {
                    event.addCustomFlag(value, withKey: key)
                }
            }

            self.clearPendingWrapperRouteOnMain()
            MParticle.sharedInstance().logScreenEvent(event)
            result(true)
        } else {
            print("Incorrect argument for \(call.method) iOS method")
            result(false)
        }
    case "reportWrapperRoute":
        self.reportWrapperRoute(call, result: result)
    case "clearWrapperRoute":
        self.runOnMain { [weak self] in
            self?.clearPendingWrapperRoute()
            result(true)
        }
    case "replayPendingWrapperRoute":
        self.runOnMain { [weak self] in
            guard let self = self else {
                result(true)
                return
            }
            self.replayPendingWrapperRouteIfReady()
            result(self.pendingWrapperRoute == nil)
        }
    case "setATTStatus":
        if let callArguments = call.arguments as? [String: Any],
           let rawATTStatus = callArguments["attStatus"] as? NSNumber,
           let attStatus = MPATTAuthorizationStatus(rawValue:UInt(truncating: rawATTStatus)) {
            let timestamp = callArguments["timestampInMillis"] as? NSNumber
            MParticle.sharedInstance().setATTStatus(attStatus, withATTStatusTimestampMillis: timestamp)
            result(true)
        } else {
            print("Incorrect argument for \(call.method) iOS method")
            result(false)
        }
    case "setOptOut":
        if let callArguments = call.arguments as? [String: Any],
           let optOutVal = callArguments["optOutBoolean"] as? Bool {
            if optOutVal {
                self.clearPendingWrapperRouteOnMain()
            }
            MParticle.sharedInstance().optOut = optOutVal
            result(true)
        } else {
            print("Incorrect argument for \(call.method) iOS method")
            result(false)
        }
    case "upload":
        MParticle.sharedInstance().upload()
        result(true)
    // identity methods:
    case "identify":
      if let callArguments = call.arguments as? [String: Any],
         let requestDictionary = callArguments["identityRequest"] as? [NSNumber: String] {
        let identityRequest = createIdentityRequest(identitiesKeyedOnType: requestDictionary);
          MParticle.sharedInstance().identity.identify(identityRequest, completion: {(identityResult: MPIdentityApiResult?, error: Error?) in
            result(convertToIdentityResultJson(result: identityResult, error: error))
          })
      } else {
        result(FlutterError(code: "INVALID_ARGUMENTS", message: "identityRequest is required for identify", details: nil))
      }
      break;
    case "login":
      if let callArguments = call.arguments as? [String: Any],
         let requestDictionary = callArguments["identityRequest"] as? [NSNumber: String] {
        let identityRequest = createIdentityRequest(identitiesKeyedOnType: requestDictionary)
          MParticle.sharedInstance().identity.login(identityRequest, completion: {(identityResult: MPIdentityApiResult?, error: Error?) in
            result(convertToIdentityResultJson(result: identityResult, error: error))
          })
      } else {
        result(FlutterError(code: "INVALID_ARGUMENTS", message: "identityRequest is required for login", details: nil))
      }
      break;
    case "logout":
      if let callArguments = call.arguments as? [String: Any],
         let requestDictionary = callArguments["identityRequest"] as? [NSNumber: String] {
        let identityRequest = createIdentityRequest(identitiesKeyedOnType: requestDictionary)
          MParticle.sharedInstance().identity.logout(identityRequest, completion: {(identityResult: MPIdentityApiResult?, error: Error?) in
            result(convertToIdentityResultJson(result: identityResult, error: error))
          })
      } else {
        result(FlutterError(code: "INVALID_ARGUMENTS", message: "identityRequest is required for logout", details: nil))
      }
      break;
    case "modify":
      if let callArguments = call.arguments as? [String: Any],
         let requestDictionary = callArguments["identityRequest"] as? [NSNumber: String] {
        let identityRequest = createIdentityRequest(identitiesKeyedOnType: requestDictionary)
        MParticle.sharedInstance().identity.modify(identityRequest, completion: {(identityResult: MPIdentityApiResult?, error: Error?) in
            result(convertToIdentityResultJson(result: identityResult, error: error))
        })
      } else {
        print("Incorrect argument for \(call.method) iOS method: identityRequest is required for modify")
        result(FlutterError(code: "INVALID_ARGUMENTS", message: "identityRequest is required for modify", details: nil))
      }
      break;
    // user methods
    case "getAttributions":
        if let attributions = MParticle.sharedInstance().attributionInfo() {
            var dictionary: [String: Any] = [:]
            for (kitId,attributionResult) in attributions {
                var attributionDict: [String: Any] = [:]
                attributionDict["linkParameters"] = attributionResult.linkInfo
                attributionDict["kitId"] = attributionResult.kitCode
                dictionary[kitId.stringValue] = attributionDict
            }

            result(asStringForStringKey(jsonDictionary: dictionary))
        } else {
            result("")
        }
    case "getMPID":
        if let user = MParticle.sharedInstance().identity.currentUser {
            result(user.userId.stringValue)
        } else {
            result("0")
        }
    case "getFirstSeen":
        if let callArguments = call.arguments as? [String: Any],
           let mpidString = callArguments["mpid"] as? String,
           let mpid = Int(mpidString),
           let user = MParticle.sharedInstance().identity.getUser(NSNumber(value:mpid)) {
            // TimeInterval is provided in seconds while Dart expects epoch time in ms
            result(String(Int64((user.firstSeen.timeIntervalSince1970 * 1000).rounded())))
        } else {
            result("0")
        }
    case "getLastSeen":
        if let callArguments = call.arguments as? [String: Any],
           let mpidString = callArguments["mpid"] as? String,
           let mpid = Int(mpidString),
           let user = MParticle.sharedInstance().identity.getUser(NSNumber(value:mpid)) {
            // TimeInterval is provided in seconds while Dart expects epoch time in ms
            result(String(Int64((user.lastSeen.timeIntervalSince1970 * 1000).rounded())))
        } else {
            result("0")
        }
    case "getUserAttributes":
        if let callArguments = call.arguments as? [String: Any],
           let mpidString = callArguments["mpid"] as? String,
           let mpid = Int(mpidString),
           let user = MParticle.sharedInstance().identity.getUser(NSNumber(value:mpid)) {
            result(asStringForStringKey(jsonDictionary: user.userAttributes))
        } else {
            result("")
        }
    case "getUserIdentities":
        if let callArguments = call.arguments as? [String: Any],
           let mpidString = callArguments["mpid"] as? String,
           let mpid = Int(mpidString),
           let user = MParticle.sharedInstance().identity.getUser(NSNumber(value:mpid)) {
            result(asStringForNumberKey(numberDictionary: user.identities))
        } else {
            result("")
        }
    case "incrementUserAttribute":
        if let callArguments = call.arguments as? [String: Any],
           let attributeKey = callArguments["attributeKey"] as? String,
           let attributeValue = callArguments["attributeValue"] as? NSNumber,
           let mpidString = callArguments["mpid"] as? String,
           let mpid = Int(mpidString),
           let user = MParticle.sharedInstance().identity.getUser(NSNumber(value:mpid)) {
            user.incrementUserAttribute(attributeKey, byValue: attributeValue)
            result(true)
        } else {
            result(false)
        }
    case "removeUserAttribute":
        if let callArguments = call.arguments as? [String: Any],
           let attributeKey = callArguments["attributeKey"] as? String,
           let mpidString = callArguments["mpid"] as? String,
           let mpid = Int(mpidString),
           let user = MParticle.sharedInstance().identity.getUser(NSNumber(value:mpid)) {
            user.removeAttribute(attributeKey)
            result(true)
        } else {
            result(false)
        }
    case "setUserAttribute":
        if let callArguments = call.arguments as? [String: Any],
           let attributeKey = callArguments["attributeKey"] as? String,
           let attributeValue = callArguments["attributeValue"],
           let mpidString = callArguments["mpid"] as? String,
           let mpid = Int64(mpidString),
           let user = MParticle.sharedInstance().identity.getUser(NSNumber(value:mpid)) {
            user.setUserAttribute(attributeKey, value: attributeValue)
            result(true)
        } else {
            result(false)
        }
    case "setUserAttributeArray":
        if let callArguments = call.arguments as? [String: Any],
           let attributeKey = callArguments["attributeKey"] as? String,
           let attributeValue = callArguments["attributeValue"] as? [String],
           let mpidString = callArguments["mpid"] as? String,
           let mpid = Int64(mpidString),
           let user = MParticle.sharedInstance().identity.getUser(NSNumber(value:mpid)) {
            user.setUserAttributeList(attributeKey, values: attributeValue)
            result(true)
        } else {
            result(false)
        }
    case "setUserTag":
        if let callArguments = call.arguments as? [String: Any],
           let attributeKey = callArguments["attributeKey"] as? String,
           let mpidString = callArguments["mpid"] as? String,
           let mpid = Int64(mpidString),
           let user = MParticle.sharedInstance().identity.getUser(NSNumber(value:mpid)) {
            user.setUserTag(attributeKey)
            result(true)
        } else {
            result(false)
        }
    case "getGDPRConsentState":
        if let callArguments = call.arguments as? [String: Any],
           let mpidString = callArguments["mpid"] as? String,
           let mpid = Int(mpidString),
           let user = MParticle.sharedInstance().identity.getUser(NSNumber(value:mpid)) {
            var gdprConsentDictionary = [String: Any]()
            if let gdprConsent = user.consentState()?.gdprConsentState() {
                for purpose in gdprConsent.keys {
                    let consentObject = gdprConsent[purpose]
                    var consentDictionary = [String: Any]()
                    consentDictionary["consented"] = consentObject?.consented
                    consentDictionary["document"] = consentObject?.document
                    consentDictionary["timestamp"] = consentObject.map { Int64(($0.timestamp.timeIntervalSince1970 * 1000).rounded()) }
                    consentDictionary["location"] = consentObject?.location
                    consentDictionary["hardwareId"] = consentObject?.hardwareId
                    gdprConsentDictionary[purpose] = consentDictionary
                }
            }
            result(asStringForStringKey(jsonDictionary: gdprConsentDictionary))
        } else {
            result("")
        }
    case "addGDPRConsentState":
        if let callArguments = call.arguments as? [String: Any],
           let consented = callArguments["consented"] as? Bool,
           let purpose = callArguments["purpose"] as? String,
           let mpidString = callArguments["mpid"] as? String,
           let mpid = Int64(mpidString),
           let user = MParticle.sharedInstance().identity.getUser(NSNumber(value:mpid)) {
               let consentGDPR = MPGDPRConsent()
               consentGDPR.consented = consented
               consentGDPR.document = callArguments["document"] as? String
               if let timestampNumber = callArguments["timestamp"] as? NSNumber {
                   consentGDPR.timestamp = Date(timeIntervalSince1970: timestampNumber.doubleValue/1000)
               }
               consentGDPR.location = callArguments["location"] as? String
               consentGDPR.hardwareId = callArguments["hardwareId"] as? String

               let newConsentState = MPConsentState()
               if let existingConsentState = user.consentState() {
                   if let priorCCPA = existingConsentState.ccpaConsentState() {
                       newConsentState.setCCPA(priorCCPA)
                   }
                   newConsentState.setGDPR(existingConsentState.gdprConsentState())
               }

               newConsentState.addGDPRConsentState(consentGDPR, purpose: purpose)
               user.setConsentState(newConsentState)
               result(true)
        } else {
            print("Incorrect argument for \(call.method) iOS method")
            result(false)
        }
    case "removeGDPRConsentState":
        if let callArguments = call.arguments as? [String: Any],
           let purpose = callArguments["purpose"] as? String,
           let mpidString = callArguments["mpid"] as? String,
           let mpid = Int64(mpidString),
           let user = MParticle.sharedInstance().identity.getUser(NSNumber(value:mpid)),
           let consentState = user.consentState() {
            consentState.removeGDPRConsentState(withPurpose: purpose)
            user.setConsentState(consentState)
            result(true)
        } else {
            print("Incorrect argument for \(call.method) iOS method")
            result(false)
        }
    case "getCCPAConsentState":
        if let callArguments = call.arguments as? [String: Any],
           let mpidString = callArguments["mpid"] as? String,
           let mpid = Int(mpidString),
           let user = MParticle.sharedInstance().identity.getUser(NSNumber(value:mpid)) {
            var ccpaConsentDictionary = [String: Any]()
            if let consentObject = user.consentState()?.ccpaConsentState() {
                ccpaConsentDictionary["consented"] = consentObject.consented
                ccpaConsentDictionary["document"] = consentObject.document
                ccpaConsentDictionary["timestamp"] = Int64((consentObject.timestamp.timeIntervalSince1970 * 1000).rounded())
                ccpaConsentDictionary["location"] = consentObject.location
                ccpaConsentDictionary["hardwareId"] = consentObject.hardwareId
            }
            result(asStringForStringKey(jsonDictionary: ccpaConsentDictionary))
        } else {
            result("")
        }
    case "addCCPAConsentState":
        if let callArguments = call.arguments as? [String: Any],
           let consented = callArguments["consented"] as? Bool,
           let mpidString = callArguments["mpid"] as? String,
           let mpid = Int64(mpidString),
           let user = MParticle.sharedInstance().identity.getUser(NSNumber(value:mpid)) {
               let consentCCPA = MPCCPAConsent()
               consentCCPA.consented  = consented
               consentCCPA.document = callArguments["document"] as? String
               if let timestampNumber = callArguments["timestamp"] as? NSNumber {
                   let timestamp = Date(timeIntervalSince1970: timestampNumber.doubleValue/1000)
                   consentCCPA.timestamp = timestamp
               }
               consentCCPA.location = callArguments["location"] as? String
               consentCCPA.hardwareId = callArguments["hardwareId"] as? String

            let newConsentState = MPConsentState()
            if let existingConsentState = user.consentState() {
                newConsentState.setGDPR(existingConsentState.gdprConsentState())
            }
            newConsentState.setCCPA(consentCCPA)
            user.setConsentState(newConsentState)
            result(true)
        } else {
            print("Incorrect argument for \(call.method) iOS method")
            result(false)
        }
    case "removeCCPAConsentState":
        if let callArguments = call.arguments as? [String: Any],
           let mpidString = callArguments["mpid"] as? String,
           let mpid = Int64(mpidString),
           let user = MParticle.sharedInstance().identity.getUser(NSNumber(value:mpid)),
           let consentState = user.consentState() {
            consentState.removeCCPAConsentState()
            user.setConsentState(consentState)
            result(true)
        } else {
            print("Incorrect argument for \(call.method) iOS method")
            result(false)
        }
    case "aliasUsers":
        if let callArguments = call.arguments as? [String: Any],
           let aliasRequestArguments = callArguments["aliasRequest"] as? [String: Any],
           let sourceMPIDString = aliasRequestArguments["sourceMpid"] as? String,
           let destinationMPIDString = aliasRequestArguments["destinationMpid"] as? String,
           let sourceMPIDInteger = Int64(sourceMPIDString),
           let destinationMPIDInteger = Int64(destinationMPIDString) {
            // TimeInterval is expected to be seconds while Dart provide epoch time as ms
            if let startTimeNumber = aliasRequestArguments["startTime"] as? NSNumber,
               let endTimeNumber = aliasRequestArguments["endTime"] as? NSNumber {
                let startTime = Date(timeIntervalSince1970: startTimeNumber.doubleValue/1000)
                let endTime = Date(timeIntervalSince1970: endTimeNumber.doubleValue/1000)
                let request = MPAliasRequest(sourceMPID: NSNumber(value:sourceMPIDInteger),
                                             destinationMPID: NSNumber(value:destinationMPIDInteger),
                                             startTime: startTime,
                                             endTime: endTime)
                MParticle.sharedInstance().identity.aliasUsers(request)
                result(true)
            } else {
                if let sourceUser = MParticle.sharedInstance().identity.getUser(NSNumber(value:sourceMPIDInteger)),
                   let destinationUser = MParticle.sharedInstance().identity.getUser(NSNumber(value:destinationMPIDInteger)) {
                    let request = MPAliasRequest(sourceUser:sourceUser, destinationUser:destinationUser)
                    MParticle.sharedInstance().identity.aliasUsers(request)
                    result(true)
                } else {
                    result(false)
                }
            }
        } else {
            result(false)
        }
    case "logCommerceEvent":
        if let callArguments = call.arguments as? [String: Any],
           let commerceArguments = callArguments["commerceEvent"] as? [String: Any] {
            let event: MPCommerceEvent
            if let rawActionType = commerceArguments["productActionType"] as? NSNumber,
               let actionType = MPCommerceEventAction(rawValue:UInt(truncating: rawActionType)) {
                event = MPCommerceEvent.init(action: actionType)
            } else if let rawActionType = commerceArguments["promotionActionType"] as? NSNumber,
                      let actionType = MPPromotionAction(rawValue:UInt(truncating: rawActionType)) {
                let container = MPPromotionContainer.init(action: actionType, promotion: nil)

                if let rawPromotions = commerceArguments["promotions"] as? [[String: Any]] {
                    for rawPromotion in rawPromotions {
                        let promotion = MPPromotion.init()
                        promotion.promotionId = rawPromotion["promotionId"] as? String
                        promotion.creative = rawPromotion["creative"] as? String
                        promotion.name = rawPromotion["name"] as? String
                        promotion.position = rawPromotion["position"] as? String

                        container .addPromotion(promotion)
                    }
                }

                event = MPCommerceEvent.init(promotionContainer: container)
            } else {
                event = MPCommerceEvent.init(impressionName: nil, product: nil)
            }
            // Optional Products on Commerce Event
            if let rawProducts = commerceArguments["products"] as? [[String: Any]] {
                for rawProduct in rawProducts {
                    if let newProduct = convertToMPProduct(productJSON: rawProduct) {
                        event.addProduct(newProduct)
                    }
                }
            }

            // Optional Transaction Attributes
            if let rawTransactionAttributes = commerceArguments["transactionAttributes"] as? [String: Any] {
                let attributes = MPTransactionAttributes.init()
                if let affiliation = rawTransactionAttributes["affiliation"] as? String {
                    attributes.affiliation = affiliation
                }
                if let couponCode = rawTransactionAttributes["couponCode"] as? String {
                    attributes.couponCode = couponCode
                }
                if let shipping = rawTransactionAttributes["shipping"] as? NSNumber {
                    attributes.shipping = shipping
                }
                if let tax = rawTransactionAttributes["tax"] as? NSNumber {
                    attributes.tax = tax
                }
                if let revenue = rawTransactionAttributes["revenue"] as? NSNumber {
                    attributes.revenue = revenue
                }
                if let transactionId = rawTransactionAttributes["transactionId"] as? String {
                    attributes.transactionId = transactionId
                }

                event.transactionAttributes = attributes
            }

            let customAttributes = commerceArguments["customAttributes"] as? [String: Any]
            event.customAttributes = customAttributes
            if let customFlags = commerceArguments["customFlags"] as? [String: String] {
                for (key, value) in customFlags {
                    event.addCustomFlag(value, withKey: key)
                }
            }

            if let rawImpressions = commerceArguments["impressions"] as? [[String: Any]] {
                for rawImpression in rawImpressions {
                    if let listName = rawImpression["impressionListName"] as? String,
                       let rawProducts = rawImpression["products"] as? [[String: Any]] {
                        for rawProduct in rawProducts {
                            if let newProduct = convertToMPProduct(productJSON: rawProduct) {
                                event.addImpression(newProduct, listName: listName)
                            }
                        }
                    }
                }
            }

            // Optionable Properties on MPCommerceEvent
            if let checkoutOptions = commerceArguments["checkoutOptions"] as? String {
                event.checkoutOptions = checkoutOptions
            }
            if let currency = commerceArguments["currency"] as? String {
                event.currency = currency
            }
            if let productListName = commerceArguments["productListName"] as? String {
                event.productListName = productListName
            }
            if let productListSource = commerceArguments["productListSource"] as? String {
                event.productListSource = productListSource
            }
            if let screenName = commerceArguments["screenName"] as? String {
                event.screenName = screenName
            }
            // ??? checkoutStep is deprecated for iOS
            if let checkoutStep = commerceArguments["checkoutStep"] as? NSNumber {
                event.checkoutStep = checkoutStep.intValue
            }
            if let nonInteractive = commerceArguments["nonInteractive"] as? Bool {
                event.nonInteractive = nonInteractive
            }
            if let shouldUploadEvent = commerceArguments["shouldUploadEvent"] as? Bool {
                event.shouldUploadEvent = shouldUploadEvent
            }

            MParticle.sharedInstance().logEvent(event)
            result(true)
        } else {
            print("Incorrect argument for \(call.method) iOS method")
            result(false)
        }
    case "setSdkVersion":
        MParticle._setWrapperSdk_internal(MPWrapperSdk.flutter, version: MparticleFlutterSdkPlugin.wrapperSdkVersion)
        result(true)
    case "roktSubscribeToEvents":
        if let callArguments = call.arguments as? [String: Any],
           let identifier = callArguments["identifier"] as? String {
            roktEventHandler.subscribeToEvents(identifier: identifier)
            result(true)
        } else {
            print("Incorrect argument for \(call.method) iOS method")
            result(FlutterError(code: "INVALID_ARGUMENTS", message: "Missing identifier", details: nil))
        }
    case "roktSelectPlacements":
        if let callArguments = call.arguments as? [String: Any],
            let placementId = callArguments["placementId"] as? String {
            let attributes = convertToStringMap(callArguments["attributes"])

            var placeholders: [String: RoktEmbeddedView] = [:]
            if let placeholderDict = callArguments["placeholders"] as? [Int64: String] {
                for (key, value) in placeholderDict {
                    if let roktLayoutView = roktLayoutFactory.platformViews[key] {
                        placeholders[value] = roktLayoutView.roktEmbeddedView
                    }
                }
            }

            var roktConfig: RoktConfig?
            if let configMap = callArguments["config"] as? [String: Any] {
                roktConfig = buildRoktConfig(configMap: configMap)
            }
            let fontFilePathMap = callArguments["fontFilePathMap"] as? Dictionary<String, String>
            if let typefaces = fontFilePathMap {
                registerPartnerFonts(typefaces)
            }
            let instance = MParticle.sharedInstance()
            let rawRouteKey = callArguments["routeKey"] as? String
            let routeKey = rawRouteKey.flatMap { key in
                key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : key
            }

            let onEvent: @convention(block) (RoktEvent) -> Void = { [weak self] event in
                guard let self = self else { return }
                if let sizeChangedEvent = event as? RoktEvent.EmbeddedSizeChanged,
                   let placeholderDict = callArguments["placeholders"] as? [Int64: String] {
                    for (key, _) in placeholderDict {
                        guard let platformView = self.roktLayoutFactory.platformViews[key] else {
                            continue
                        }
                        platformView.sendUpdatedHeight(height: sizeChangedEvent.updatedHeight)
                    }
                }
            }
            let roktKit = instance.rokt
            if let routeKey = routeKey,
               roktKit.responds(to: Self.selectPlacementsForWrapperRouteSelector),
               let imp = roktKit.method(for: Self.selectPlacementsForWrapperRouteSelector) {
                let function = unsafeBitCast(imp, to: SelectPlacementsForWrapperRouteIMP.self)
                function(
                    roktKit,
                    Self.selectPlacementsForWrapperRouteSelector,
                    placementId as NSString,
                    attributes as NSDictionary,
                    placeholders as NSDictionary,
                    roktConfig,
                    onEvent,
                    routeKey as NSString
                )
            } else {
                roktKit.selectPlacements(
                    placementId,
                    attributes: attributes,
                    embeddedViews: placeholders,
                    config: roktConfig,
                    onEvent: onEvent
                )
            }
            result(true)
        } else {
            print("Incorrect argument for \(call.method) iOS method")
            result(FlutterError(code: "INVALID_ARGUMENTS", message: "Missing placementId", details: nil))
        }
    case "roktPurchaseFinalized":
        if let callArguments = call.arguments as? [String: Any],
           let placementId = callArguments["placementId"] as? String,
           let catalogItemId = callArguments["catalogItemId"] as? String,
           let success = callArguments["success"] as? Bool {
            MParticle.sharedInstance().rokt.purchaseFinalized(placementId, catalogItemId: catalogItemId, success: success)
            result(true)
        } else {
            print("Incorrect argument for \(call.method) iOS method")
            result(FlutterError(code: "INVALID_ARGUMENTS", message: "Missing placementId or catalogItemId or success", details: nil))
        }
    case "roktSelectShoppableAds":
        if let callArguments = call.arguments as? [String: Any],
           let identifier = callArguments["identifier"] as? String {
            let attributes = convertToStringMap(callArguments["attributes"])
            var roktConfig: RoktConfig?
            if let configMap = callArguments["config"] as? [String: Any] {
                roktConfig = buildRoktConfig(configMap: configMap)
            }

            MParticle.sharedInstance().rokt.selectShoppableAds(
                identifier,
                attributes: attributes,
                config: roktConfig,
                onEvent: nil
            )
            result(true)
        } else {
            print("Incorrect argument for \(call.method) iOS method")
            result(FlutterError(code: "INVALID_ARGUMENTS", message: "Missing identifier", details: nil))
        }
    default:
        print("mParticle flutter SDK for iOS does not support \(call.method)")
        result(FlutterMethodNotImplemented)
    }
  }

  private func convertToStringMap(_ raw: Any?) -> [String: String] {
    guard let dict = raw as? [String: Any] else { return [:] }
    var mapped: [String: String] = [:]
    for (key, value) in dict {
      if value is NSNull {
        continue
      } else if let str = value as? String {
        mapped[key] = str
      } else if let num = value as? NSNumber {
        if CFGetTypeID(num) == CFBooleanGetTypeID() {
          mapped[key] = num.boolValue ? "true" : "false"
        } else {
          mapped[key] = num.stringValue
        }
      } else {
        mapped[key] = String(describing: value)
      }
    }
    return mapped
  }

  private func registerPartnerFonts(_ typefaces: Dictionary<String, String>) {
    let bundle = Bundle.main
    for (_, fileName) in typefaces {
        let fontKey = registrar.lookupKey(forAsset: fileName)
        let path = bundle.path(forResource: fontKey, ofType: nil)
        var errorRef: Unmanaged<CFError>? = nil
        guard let filePath = path, path?.isEmpty == false else {
            continue
        }
        let fontUrl = NSURL(fileURLWithPath: filePath)
        CTFontManagerRegisterFontsForURL(fontUrl, .process, &errorRef)
    }
  }

  private func runOnMain(_ work: @escaping () -> Void) {
    if Thread.isMainThread {
      work()
    } else {
      DispatchQueue.main.async(execute: work)
    }
  }

  private func clearPendingWrapperRouteOnMain() {
    runOnMain { [weak self] in
      self?.clearPendingWrapperRoute()
    }
  }

  private func clearPendingWrapperRoute() {
    pendingWrapperRoute = nil
  }

  private func replayPendingWrapperRouteIfReady() {
    guard let route = pendingWrapperRoute else {
      return
    }
    let instance = MParticle.sharedInstance()
    if instance.optOut {
      clearPendingWrapperRoute()
      return
    }
    guard instance.responds(to: Self.reportWrapperRouteSelector),
          let imp = instance.method(for: Self.reportWrapperRouteSelector) else {
      clearPendingWrapperRoute()
      return
    }
    guard let hostController = resolveHostViewController() else {
      return
    }
    clearPendingWrapperRoute()
    let function = unsafeBitCast(imp, to: ReportWrapperRouteIMP.self)
    function(
      instance,
      Self.reportWrapperRouteSelector,
      route.screenName as NSString,
      route.routeKey as NSString?,
      route.attributes as NSDictionary?,
      hostController
    )
  }

  private func reportWrapperRoute(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard let callArguments = call.arguments as? [String: Any],
          let screenName = callArguments["screenName"] as? String,
          !screenName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      runOnMain { [weak self] in
        self?.clearPendingWrapperRoute()
        result(false)
      }
      return
    }
    let rawRouteKey = callArguments["routeKey"] as? String
    let routeKey = rawRouteKey.flatMap { key in
      key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : key
    }
    let rawAttributes = callArguments["attributes"] as? [String: Any]
    let sanitizedAttributes: [String: String]? = rawAttributes.flatMap { attrs in
      var filtered: [String: String] = [:]
      for (key, value) in attrs {
        if let stringValue = value as? String {
          filtered[key] = stringValue
        }
      }
      return filtered.isEmpty ? nil : filtered
    }
    let route = WrapperRouteArgs(
      screenName: screenName,
      routeKey: routeKey,
      attributes: sanitizedAttributes
    )

    runOnMain { [weak self] in
      guard let self = self else {
        result(false)
        return
      }
      let instance = MParticle.sharedInstance()
      if instance.optOut {
        self.clearPendingWrapperRoute()
        result(false)
        return
      }
      guard instance.responds(to: Self.reportWrapperRouteSelector),
            let imp = instance.method(for: Self.reportWrapperRouteSelector) else {
        if !Self.loggedUnsupportedWrapperRouteSpi {
          Self.loggedUnsupportedWrapperRouteSpi = true
          NSLog("[mParticle] Automatic wrapper screen tracking requires mParticle Apple SDK 9.11.0 or later via Swift Package Manager; ignoring reportWrapperRoute.")
        }
        self.clearPendingWrapperRoute()
        result(false)
        return
      }
      guard let hostController = self.resolveHostViewController() else {
        self.pendingWrapperRoute = route
        result(true)
        return
      }
      self.clearPendingWrapperRoute()
      let function = unsafeBitCast(imp, to: ReportWrapperRouteIMP.self)
      function(
        instance,
        Self.reportWrapperRouteSelector,
        route.screenName as NSString,
        route.routeKey as NSString?,
        route.attributes as NSDictionary?,
        hostController
      )
      result(true)
    }
  }

  private func resolveHostViewController() -> UIViewController? {
    // Flutter 3.38+ exposes viewController on FlutterPluginRegistrar (scene- and
    // extension-safe, scoped to this engine). Query dynamically to keep building
    // against Flutter 3.19-3.37.
    if registrar.responds(to: Self.registrarViewControllerSelector) {
      return registrar.perform(Self.registrarViewControllerSelector)?
        .takeUnretainedValue() as? UIViewController
    }
    // On Flutter < 3.38, scan the host app's windows for an exact
    // binaryMessenger match with no fallback to another engine or root view.
    guard let app = Self.sharedApplicationIfAvailable() else {
      return nil
    }
    return findMatchingFlutterViewController(in: app)
  }

  private static func sharedApplicationIfAvailable() -> UIApplication? {
    // Look up sharedApplication dynamically so APPLICATION_EXTENSION_API_ONLY=YES builds succeed.
    if Bundle.main.bundlePath.hasSuffix(".appex") {
      return nil
    }
    guard let method = class_getClassMethod(UIApplication.self, sharedApplicationSelector) else {
      return nil
    }
    let imp = method_getImplementation(method)
    let function = unsafeBitCast(imp, to: SharedApplicationIMP.self)
    return function(UIApplication.self, sharedApplicationSelector)
  }

  private func findMatchingFlutterViewController(in app: UIApplication) -> UIViewController? {
    let scenes = app.connectedScenes.compactMap { $0 as? UIWindowScene }
    let orderedScenes =
      scenes.filter { $0.activationState == .foregroundActive }
      + scenes.filter { $0.activationState == .foregroundInactive }
      + scenes.filter {
        $0.activationState != .foregroundActive && $0.activationState != .foregroundInactive
      }

    var candidateWindows: [UIWindow] = []
    var seenWindows = Set<ObjectIdentifier>()
    func appendWindow(_ window: UIWindow?) {
      guard let window else { return }
      if seenWindows.insert(ObjectIdentifier(window)).inserted {
        candidateWindows.append(window)
      }
    }

    for scene in orderedScenes {
      for window in scene.windows where window.isKeyWindow { appendWindow(window) }
      for window in scene.windows where !window.isKeyWindow && !window.isHidden { appendWindow(window) }
      for window in scene.windows where !window.isKeyWindow && window.isHidden { appendWindow(window) }
    }
    if let delegateWindow = app.delegate?.window ?? nil {
      appendWindow(delegateWindow)
    }
    if let legacyWindows = app.value(forKey: "windows") as? [UIWindow] {
      for window in legacyWindows where window.isKeyWindow { appendWindow(window) }
      for window in legacyWindows where !window.isKeyWindow && !window.isHidden { appendWindow(window) }
      for window in legacyWindows where !window.isKeyWindow && window.isHidden { appendWindow(window) }
    }

    for window in candidateWindows {
      guard let root = window.rootViewController else { continue }
      var visited = Set<ObjectIdentifier>()
      if let exactHost = findFlutterViewController(from: root, visited: &visited) {
        return exactHost
      }
    }
    return nil
  }

  private func findFlutterViewController(
    from controller: UIViewController,
    visited: inout Set<ObjectIdentifier>
  ) -> UIViewController? {
    guard visited.insert(ObjectIdentifier(controller)).inserted else { return nil }

    if let presented = controller.presentedViewController,
       let nested = findFlutterViewController(from: presented, visited: &visited) {
      return nested
    }
    if let nav = controller as? UINavigationController,
       let top = nav.topViewController,
       let nested = findFlutterViewController(from: top, visited: &visited) {
      return nested
    }
    if let tab = controller as? UITabBarController,
       let selected = tab.selectedViewController,
       let nested = findFlutterViewController(from: selected, visited: &visited) {
      return nested
    }
    for child in controller.children.reversed() {
      if let nested = findFlutterViewController(from: child, visited: &visited) {
        return nested
      }
    }
    guard let flutterController = controller as? FlutterViewController else {
      return nil
    }
    return ObjectIdentifier(flutterController.binaryMessenger as AnyObject)
      == ObjectIdentifier(messenger as AnyObject)
      ? flutterController
      : nil
  }
}

private func buildRoktConfig(configMap: [String: Any]) -> RoktConfig? {
    let configBuilder = RoktConfig.Builder()
    var isConfigEmpty = true

    if let colorModeString = configMap["colorMode"] as? String {
        isConfigEmpty = false
        switch colorModeString {
        case "dark":
            configBuilder.colorMode(.dark)
        case "light":
            configBuilder.colorMode(.light)
        default:
            configBuilder.colorMode(.system)
        }
    }

    if let cacheConfigMap = configMap["cacheConfig"] as? [String: Any] {
        isConfigEmpty = false
        let cacheDuration = (cacheConfigMap["cacheDurationInSeconds"] as? NSNumber)?.doubleValue ?? 0
        let cacheAttributes = cacheConfigMap["cacheAttributes"] as? [String: String]
        let cacheConfig = RoktConfig.CacheConfig(cacheDuration: cacheDuration, cacheAttributes: cacheAttributes)
        configBuilder.cacheConfig(cacheConfig)
    }

    return isConfigEmpty ? nil : configBuilder.build()
}

private func asStringForStringKey(jsonDictionary: [String : Any]) -> String {
  do {
    let data = try JSONSerialization.data(withJSONObject: jsonDictionary, options: .prettyPrinted)
    return String(data: data, encoding: String.Encoding.utf8) ?? ""
  } catch {
    return ""
  }
}

private func asStringForNumberKey(numberDictionary: [NSNumber : Any]) -> String {
    var jsonDictionary: [String: Any] = [:]
    for (key,value) in numberDictionary {
        jsonDictionary[key.stringValue] = value
    }

    return asStringForStringKey(jsonDictionary: jsonDictionary)
}

private func createIdentityRequest(identitiesKeyedOnType: [NSNumber: String]) -> MPIdentityApiRequest {
    let identityRequest = MPIdentityApiRequest.withEmptyUser()

  for (key,value) in identitiesKeyedOnType {
    if let identityType = MPIdentity(rawValue:UInt(truncating: key)) {
      identityRequest.setIdentity(value, identityType: identityType)
    }
  }

  return identityRequest
}

private func convertToIdentityResultJson(result: MPIdentityApiResult?, error: Error?) -> String {
    let responseDict = NSMutableDictionary()
    if let nsError = error as NSError? {
      let code = nsError.code
      responseDict.setValue(code, forKey: "http_code")
      let errorDict = NSMutableDictionary()
      errorDict.setValue(String(code), forKey: "code")
      errorDict.setValue(nsError.localizedDescription, forKey: "message")
      responseDict.setValue([errorDict], forKey: "errors")
      responseDict.setValue("ios", forKey: "platform")
    }
    if let result = result {
       responseDict.setValue(String(describing: result.user.userId), forKey: "mpid")
       if let previousUser = result.previousUser {
        responseDict.setValue(String(describing: previousUser.userId), forKey: "previous_mpid")
       }
    }
    if (responseDict["mpid"] == nil) {
        let mpid = MParticle.sharedInstance().identity.currentUser?.userId ?? 0
        responseDict.setValue(String(describing: mpid), forKey: "mpid")
    }
    do {
        let jsonData = try JSONSerialization.data(withJSONObject: responseDict, options: JSONSerialization.WritingOptions()) as NSData
        let jsonString: String = String(data: jsonData as Data, encoding: String.Encoding.utf8) ?? "" as String
        return jsonString
    } catch _ {
        return "{\"errors\": [{\"code\": 0, \"message\": \"error serializing Identity response\"]}"
    }
}

private func convertToMPProduct(productJSON: [String: Any]) -> MPProduct? {
    if let name = productJSON["name"] as? String,
       let sku = productJSON["sku"] as? String,
       let price = productJSON["price"] as? NSNumber {
        let newProduct = MPProduct.init()
        newProduct.name = name
        newProduct.sku = sku
        newProduct.price = price
        if let quantity = productJSON["quantity"] as? NSNumber {
            newProduct.quantity = quantity
        }
        if let variant = productJSON["variant"] as? String {
            newProduct.variant = variant
        }
        if let category = productJSON["category"] as? String {
            newProduct.category = category
        }
        if let brand = productJSON["brand"] as? String {
            newProduct.brand = brand
        }
        if let position = productJSON["position"] as? NSNumber {
            newProduct.position = position.uintValue
        }
        if let couponCode = productJSON["couponCode"] as? String {
            newProduct.couponCode = couponCode
        }

        if let attributes = productJSON["attributes"] as? [String:Any] {
            for (key, value) in attributes {
                newProduct[key] = value
            }
        }
        return newProduct
    }
    return nil
}
