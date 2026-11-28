//
//  ViewController.swift
//  DronePolice
//
//  Created by Miguel Mexicano Herrera on 23/05/17.
//  Copyright © 2017 Miguel Mexicano Herrera. All rights reserved.
//

import UIKit
import FBSDKLoginKit
import GoogleSignIn
import FirebaseAuth
import CoreLocation
import FirebaseCore
import FirebaseMessaging

class LoginController: BaseViewController,LoginButtonDelegate,LocationServiceDelegate,UITextFieldDelegate{//, CLLocationManagerDelegate{
    @IBOutlet weak var usuario: UITextField!
    @IBOutlet weak var contraseña: UITextField!
    @IBOutlet weak var fbButton: CustomButton!
    @IBOutlet weak var googButton: CustomButton!
    var longitud = 0.0
    var latitud = 0.0
    let restService = RestService()
    let settingsDAO = SettingsDAO()
    let utils = Utils()
    let uuid = UUID().uuidString
    
    override func viewDidLoad() {
        super.viewDidLoad()
        self.usuario.delegate = self
        self.contraseña.delegate = self
        self.navigationController?.navigationBar.setBackgroundImage(UIImage(), for: .default)
        self.navigationController?.navigationBar.shadowImage = UIImage()
        self.navigationController?.navigationBar.isTranslucent = true
        self.navigationController?.view.backgroundColor = .clear
        LocationService.sharedInstance.delegate = self
        self.setGradientBackground()
        self.setupViewResizerOnKeyboardShown()
        settingsDAO.getData()
    }
    
    override func viewDidAppear(_ animated: Bool) {
        LocationService.sharedInstance.startUpdatingLocation()
    }
    
    @IBAction func AccessUser(_ sender: Any) {
        if usuario.text == "" || contraseña.text == ""
        {
            showMessage(message: "Los campos son obligatorios", type: .error)
            return
        }
        let request = LoginRequest(latitude: latitud, longitude: longitud, imei: uuid, user: usuario.text!, password: contraseña.text!)
        showHUD()
        restService.AccessUser(request: request, completionHandler: { (response, stringResponse ,error) in
            if error != nil {
                Utils().alerta(context: self, title: "Errror en el server", mensaje: error.debugDescription)
                return
            }
            if let stringResponse = stringResponse{
                self.hideHUD()
                self.showMessage(message: stringResponse, type: .error)
                return
            }
            let token = response?.token
            let estatus = response?.estatus
            let nombreCompleto = response?.nombre
            /// verificar que hace el split
            let nombreCompletoArr = nombreCompleto?.split(separator: " ")
            // or simply:
            // let fullNameArr = fullName.characters.split{" "}.map(String.init)
            var nombre = ""
            var paterno = ""
            var materno = ""
            if(nombreCompletoArr?.count == 3){
                nombre = (String(nombreCompletoArr![0]))
                paterno = (String(nombreCompletoArr![1]))
                materno = (String(nombreCompletoArr![2]))
            }
            if nombreCompletoArr?.count == 2{
                nombre = (String(nombreCompletoArr![0]))
                paterno = (String(nombreCompletoArr![1]))
            }
            if(nombreCompletoArr?.count == 1){
                nombre = (String(nombreCompletoArr![0]))
            }
            let urlimage = ""
            Auth.auth().signIn(withEmail: self.usuario.text!, password: self.contraseña.text!) { (user, error) in
                if(error != nil){
                    Utils().alerta(context: self, title: "Error Firebase", mensaje: error.debugDescription)
                    return
                }
                // El registro del dispositivo espera a tener el token FCM; antes se mandaba vacío.
                self.fetchFCMToken { tokenfirebase in
                self.settingsDAO.insertUserInDB(idUser: self.usuario.text!, token: token!, estatus: estatus!, name: nombre, apePaterno: paterno, apeMaterno: materno, email: self.usuario.text!, urlImage: urlimage, imei: self.uuid)
                RestService().RegisterDevice(latitud: self.latitud, longitud: self.longitud, imei: self.uuid,token: tokenfirebase, completionHandler: { (respose, error) in
                    self.hideHUD()
                    if(error != nil){
                        Utils().alerta(context: self,title: "Error en el Servidor", mensaje: error.debugDescription)
                        self.settingsDAO.deleteAllSettings()
                        self.settingsDAO.getData()
                        return
                    }
                    self.settingsDAO.getData()
                    print(respose ?? "error")
                    let vc = UIStoryboard(name:"Main", bundle:nil).instantiateViewController(withIdentifier: "TabBar") as! TabBarController
                    UIApplication.shared.windows.first?.rootViewController = vc
                    UIApplication.shared.windows.first?.makeKeyAndVisible()
                })
                }
            }
        })
    }

    /// Obtiene el token FCM y llama `completion` en el hilo principal (cadena vacía si aún no existe;
    /// en ese caso AppDelegate lo registra en cuanto Firebase lo entregue).
    private func fetchFCMToken(_ completion: @escaping (String) -> Void) {
        Messaging.messaging().token { token, error in
            if let error = error {
                print("No se pudo obtener el token FCM: ", error)
            }
            DispatchQueue.main.async {
                completion(token ?? "")
            }
        }
    }
    
    
    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
    }
    
    // MARK: - Login Facebook
    func loginButtonDidLogOut(_ loginButton: FBLoginButton) {
        print("Salio de Facebook")
    }
    func loginButton(_ loginButton: FBLoginButton, didCompleteWith result: LoginManagerLoginResult?, error: Error?) {
        if error != nil {
            print(error ?? "")
            return
        }
        print("Logueado Correctamente Con Facebook")
    }
    @IBAction func CustomLoginFB(_ sender: Any) {
        guard AppDelegate.isFacebookConfigured else {
            showMessage(message: "El inicio de sesión con Facebook no está disponible por ahora.", type: .error)
            return
        }
        // "read_stream" ya no existe en Facebook y hacía fallar el login.
        LoginManager().logIn(permissions: ["email", "public_profile"], from: self){
            (result,error) in
            if error != nil{
                print("Error al loguearse: \(String(describing: error))")
                return
            }
            
            GraphRequest(graphPath: "/me", parameters: ["fields": "id,name,email,first_name,last_name"]).start{
                (connetion,result,error) in
                if error != nil{
                    print("error al obtener los parametros del perfil")
                    return
                }
                var faceid = ""
                //var name = ""
                var firstName = ""
                var lastName = ""
                var email = ""
                var facebookProfileUrl = ""
                
                if let data = result as? [String:Any] {
                    faceid = data["id"] as! String
                    //name = data["name"] as! String
                    firstName = data["first_name"] as! String
                    lastName = data["last_name"] as! String
                    email = data["email"] as! String
                    facebookProfileUrl = "http://graph.facebook.com/\(faceid)/picture?type=large"
                }
                let lastNameArr = lastName.split(separator: " ")
                var paterno = ""
                var materno = ""
                
                if lastNameArr.count > 2{
                    paterno = String(lastNameArr[0])
                    materno = String(lastNameArr[1])
                }else{
                    paterno = String(lastNameArr[0])
                }
                
                let tokenface = AccessToken.current?.tokenString
                
                let credential = FacebookAuthProvider.credential(withAccessToken: tokenface!)
                
                Auth.auth().signIn(with: credential) { (user, error) in
                    if(error != nil){
                        
                        Utils().alerta(context: self, title: "Error", mensaje: "Error con logueo firebase: \(error.debugDescription)")
                        return
                    }
                    let urlimage = URL(string: facebookProfileUrl)
                    
                    let request = SocialLoginRequest(email: email, name: firstName, apePaterno: paterno, apeMaterno: materno, numberCell: "", idSocial: "facebook", social: faceid, imei: self.uuid, latitud: self.latitud, longitud: self.longitud, urlImage: urlimage)
                    self.registerWithSocialNetwork(request: request)
                    print("se agrego a firebase")
                }
            }
        }
    }
    
    // MARK: - Login Google
    
    @IBAction func CustomGoogleSingIn(_ sender: Any) {
        GIDSignIn.sharedInstance.signIn(withPresenting: self) { [weak self] result, error in
            self?.didSignInWithGoogle(user: result?.user, error: error)
        }
    }
    
    func didSignInWithGoogle(user: GIDGoogleUser?, error: Error?) {
        guard let user = user, error == nil, let idToken = user.idToken?.tokenString else {
            print("Error al Loggearse con google: \(error.debugDescription)")
            return
        }
        let idgoogle = user.userID ?? ""
        let firstName = user.profile?.givenName ?? ""
        let lastName = user.profile?.familyName ?? ""
        let email = user.profile?.email ?? ""
        let urlimage = user.profile?.imageURL(withDimension: 400)
        
        let lastNameArr = lastName.split(separator: " ")
        // or simply:
        // let fullNameArr = fullName.characters.split{" "}.map(String.init)
        
        var paterno = ""
        var materno = ""
        
        if lastNameArr.count >= 2{
            paterno = String(lastNameArr[0])
            materno = String(lastNameArr[1])
        } else if let first = lastNameArr.first {
            paterno = String(first)
        }
        
        let credential = GoogleAuthProvider.credential(withIDToken: idToken,
                                                       accessToken: user.accessToken.tokenString)
        
        Auth.auth().signIn(with: credential) { (user, error) in
            if(error != nil){
                Utils().alerta(context: self, title: "Error", mensaje: "Error con logueo firebase: \(error.debugDescription)")
                return
            }
            print("se agrego a firebase")
            
            /*if(self.latitud == 0 || self.longitud == 0 ){
             Utils().alerta(context: self, title: "Error de Ubicacion", mensaje: "No se puede obtener la Ubicacion")
             return
             }*/
            let request = SocialLoginRequest(email: email, name: firstName, apePaterno: paterno, apeMaterno: materno, numberCell: "", idSocial: idgoogle, social: "google", imei: self.uuid, latitud: self.latitud, longitud: self.longitud, urlImage: urlimage)
            self.registerWithSocialNetwork(request: request)
            
        }
        
        
        
    }
    // MARK: Registro con Redes Sociales
    func registerWithSocialNetwork(request: SocialLoginRequest){
        restService.RegistroRedesSociales(request: request) { (response, error) in
            if(error != nil){
                Utils().alerta(context: self,title: "Error en el Servidor", mensaje: error.debugDescription)
                return
            }
            let token = response?.token
            let estatus = response?.estatus
            
            // El registro del dispositivo espera a tener el token FCM; antes se mandaba vacío.
            self.fetchFCMToken { tokenfirebase in
            self.settingsDAO.insertUserInDB(idUser: request.idSocial, token: token!, estatus: estatus ?? -1, name: request.name, apePaterno: request.apePaterno, apeMaterno: request.apeMaterno, email: request.email, urlImage: request.urlImage?.absoluteString ?? "", imei: self.uuid)
            if let urlImage = request.urlImage {
                Utils().downloadImage(url: urlImage)
            }
            RestService().RegisterDevice(latitud: self.latitud, longitud: self.longitud, imei: self.uuid,token: tokenfirebase, completionHandler: { (respose, error) in
                if(error != nil){
                    Utils().alerta(context: self,title: "Error en el Servidor", mensaje: error.debugDescription)
                    self.settingsDAO.deleteAllSettings()
                    self.settingsDAO.getData()
                    return
                }
                self.settingsDAO.getData()
                
                print(respose ?? "error")
                let vc = UIStoryboard(name:"Main", bundle:nil).instantiateViewController(withIdentifier: "TabBar") as! TabBarController
                
                self.present(vc, animated: true, completion: nil)
            })
            }
        }
    }
    
    
    func setGradientBackground() {
        let colorTop =  Utils().colorBackground.cgColor
        let colorBottom = Utils().colorDegradado.cgColor
        
        let gradientLayer = CAGradientLayer()
        gradientLayer.colors = [ colorTop, colorBottom]
        gradientLayer.locations = [ 0.60, 1.0]
        gradientLayer.frame = self.view.bounds
        
        self.view.layer.insertSublayer(gradientLayer, at: 0)
    }
    
    // MARK: LocationService Delegate
    func tracingLocation(_ currentLocation: CLLocation) {
        latitud = currentLocation.coordinate.latitude
        longitud = currentLocation.coordinate.longitude
        
    }
    
    func tracingLocationDidFailWithError(_ error: NSError) {
        print("tracing Location Error : \(error.description)")
    }
    // MARK: keyboard autoresizing
    func setupViewResizerOnKeyboardShown() {
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(keyboardWillShowForResizing),
                                               name: UIResponder.keyboardWillShowNotification,
                                               object: nil)
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(keyboardWillHideForResizing),
                                               name: UIResponder.keyboardWillHideNotification,
                                               object: nil)
    }
    
    
    
    @objc func keyboardWillShowForResizing(notification: Notification) {
        if let keyboardSize = (notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue,
           let window = self.view.window?.frame {
            // We're not just minusing the kb height from the view height because
            // the view could already have been resized for the keyboard before
            self.view.frame = CGRect(x: self.view.frame.origin.x,
                                     y: self.view.frame.origin.y,
                                     width: self.view.frame.width,
                                     height: window.origin.y + window.height - keyboardSize.height)
        } else {
            debugPrint("We're showing the keyboard and either the keyboard size or window is nil: panic widely.")
        }
    }
    
    @objc func keyboardWillHideForResizing(notification: Notification) {
        if let keyboardSize = (notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue {
            let viewHeight = self.view.frame.height
            self.view.frame = CGRect(x: self.view.frame.origin.x,
                                     y: self.view.frame.origin.y,
                                     width: self.view.frame.width,
                                     height: viewHeight + keyboardSize.height)
        } else {
            debugPrint("We're about to hide the keyboard and the keyboard size is nil. Now is the rapture.")
        }
    }
    
    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }
}

