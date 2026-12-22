//
//  ProfileSetContractTests.swift
//  REES46Tests
//
//  `POST /profile/set` with an empty string: the personal info of the demo sends an emptied last name
//  as "", and the SDK keeps it on the way; a value not given is not in the body.
//

import XCTest
@testable import REES46

final class ProfileSetContractTests: ContractTestCase {

    func test_an_empty_last_name_goes_as_the_empty_string_and_a_missing_email_and_phone_do_not_go() {
        onBothCores { sdk in
            answer("/profile/set", json: #"{"status": "success"}"#)

            _ = success(outcome {
                sdk.setProfileData(userEmail: nil, userPhone: nil, firstName: "Anna", lastName: "", completion: $0)
            })

            let sent = request(sdk, "/profile/set")
            XCTAssertEqual(sent?.body["last_name"] as? String, "", "the empty last name is kept")
            XCTAssertEqual(sent?.body["first_name"] as? String, "Anna")
            XCTAssertNil(sent?.body["email"], "no e-mail, no key")
            XCTAssertNil(sent?.body["phone"], "no phone, no key")
        }
    }
}
