class Z_CL_MM_SES_ENERGY_DPC_EXT definition
  public
  inheriting from Z_CL_MM_SES_ENERGY_DPC
  create public .

public section.

  methods /IWBEP/IF_MGW_APPL_SRV_RUNTIME~CREATE_DEEP_ENTITY
    redefinition .
protected section.

  methods AVAILABLESERVICE_GET_ENTITYSET
    redefinition .
  methods CREATE_SES
    redefinition .
  methods GET_EKGRP
    redefinition .
  methods GET_EKORG
    redefinition .
  methods PURCHASEORDEROVE_GET_ENTITYSET
    redefinition .
  methods PURCHASEORDERPOS_GET_ENTITYSET
    redefinition .
  methods PURCHASEORDERSET_GET_ENTITY
    redefinition .
  methods ADAPT_PO_POSITION
    redefinition .
private section.

  methods CHANGE_CHARACTERISTICS
    importing
      !IM_DEEP_ENTITY type ZMM_SES_DEEP_ENTITY_S
      !IM_POITEM type BAPIMEPOITEM_TP
      !IM_SERVICES type BAPIESLLC_TP
      !IM_ACCOUNT type BAPIMEPOACCOUNT_TP
      !IM_TOSERVICES type ZMM_SES_SERVICE_S
    raising
      /IWBEP/CX_MGW_BUSI_EXCEPTION .
  methods COMPLETE_ORDER
    importing
      !IM_ACCOUNT type BAPIMEPOACCOUNT_TP
      !IM_TOSERVICES type ZMM_SES_SERVICE_S
    raising
      /IWBEP/CX_MGW_BUSI_EXCEPTION .
  methods FILL_ENTRYSHEET_SERVICE
    importing
      !IM_SERVICES type BAPIESLLC
      !IM_TOSERVICES type ZMM_SES_SERVICE_T
    changing
      !LT_ENTRYSHEETSERVICE type BAPIESLLC_TP .
  methods CREATE_SES_MASS_POSTING
    importing
      !IM_DEEP_ENTITY type ZMM_SES_DEEP_ENTITY_S
      !IM_POITEM type BAPIMEPOITEM_TP
      !IM_SERVICES type BAPIESLLC_TP
      !IM_ACCOUNT type BAPIMEPOACCOUNT_TP
      !IM_PO_NUMBER type VBELN
    raising
      /IWBEP/CX_MGW_BUSI_EXCEPTION .
ENDCLASS.



CLASS Z_CL_MM_SES_ENERGY_DPC_EXT IMPLEMENTATION.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Public Method Z_CL_MM_SES_ENERGY_DPC_EXT->/IWBEP/IF_MGW_APPL_SRV_RUNTIME~CREATE_DEEP_ENTITY
* +-------------------------------------------------------------------------------------------------+
* | [--->] IV_ENTITY_NAME                 TYPE        STRING(optional)
* | [--->] IV_ENTITY_SET_NAME             TYPE        STRING(optional)
* | [--->] IV_SOURCE_NAME                 TYPE        STRING(optional)
* | [--->] IO_DATA_PROVIDER               TYPE REF TO /IWBEP/IF_MGW_ENTRY_PROVIDER
* | [--->] IT_KEY_TAB                     TYPE        /IWBEP/T_MGW_NAME_VALUE_PAIR(optional)
* | [--->] IT_NAVIGATION_PATH             TYPE        /IWBEP/T_MGW_NAVIGATION_PATH(optional)
* | [--->] IO_EXPAND                      TYPE REF TO /IWBEP/IF_MGW_ODATA_EXPAND
* | [--->] IO_TECH_REQUEST_CONTEXT        TYPE REF TO /IWBEP/IF_MGW_REQ_ENTITY_C(optional)
* | [<---] ER_DEEP_ENTITY                 TYPE REF TO DATA
* | [!CX!] /IWBEP/CX_MGW_BUSI_EXCEPTION
* | [!CX!] /IWBEP/CX_MGW_TECH_EXCEPTION
* +--------------------------------------------------------------------------------------</SIGNATURE>
  METHOD /iwbep/if_mgw_appl_srv_runtime~create_deep_entity.
    "Create one or multiple SES based on the given data
    "Note that the data is provided as a deep entity, which means that we get the data for the SES head as well as the entered services
    "and the attachments uplaoded by the vendor

    "If PoNumbersMassPosting property of the deep entity is set, we are doing a mass posting
    "Otherwise we are creating only one SES

    "Independent of the posting type, we need to do the following steps:
    "- Create the SES itself using BAPI_ENTRYSHEET_CREATE
    "- Store the attachments passed along with the SES
    "- Release the service entry sheet according to the logic described in the concept
    "  Use BAPI_ENTRYSHEET_GETRELINFO and BAPI_ENTRYSHEET_RELEASE therefore
    "- Finalize the CS order that the PO item refers to and set the CS order status if necessary depending on the service customizing
    "- Change the equipment classification for the equipment in the CS order as described in the concept
    "- Set finalization mark for PO item

    DATA: ls_deep_entity    TYPE zmm_ses_deep_entity_s,
          rt_return         TYPE TABLE OF  bapiret2,
          rt_poitem         TYPE TABLE OF  bapimepoitem,
          rt_poaddrdelivery TYPE TABLE OF bapimepoaddrdelivery,
          rt_poschedule     TYPE TABLE OF  bapimeposchedule,
          rt_services       TYPE TABLE OF bapiesllc,
          rt_poaccount      TYPE  bapimepoaccount_tp,
          is_poheader       TYPE bapimepoheader,
          lx_message_container TYPE REF TO /iwbep/if_message_container.
    TYPES: BEGIN OF ty_po_number,
             po_number TYPE ebeln,
           END OF ty_po_number.
    DATA it_po_number TYPE TABLE OF ty_po_number.
    TRY.
        io_data_provider->read_entry_data(
          IMPORTING
            es_data = ls_deep_entity
        ).

        IF ls_deep_entity-po_numbers_mass_posting IS INITIAL.


          CALL FUNCTION 'BAPI_PO_GETDETAIL1'
            EXPORTING
              purchaseorder      = ls_deep_entity-po_number
              account_assignment = 'X'
              services           = 'X'
            IMPORTING
              poheader           = is_poheader
            TABLES
              return             = rt_return
              poitem             = rt_poitem
              poaccount          = rt_poaccount
              poaddrdelivery     = rt_poaddrdelivery
              poschedule         = rt_poschedule
              poservices         = rt_services.


          me->create_ses( EXPORTING im_deep_entity = ls_deep_entity
                                    im_poitem  = rt_poitem
                                    im_services = rt_services
                                    im_account = rt_poaccount
                                          ).

          DATA(ls_toservices) = ls_deep_entity-toservices[ 1 ].
          me->change_characteristics( EXPORTING im_deep_entity = ls_deep_entity
                                                im_poitem = rt_poitem
                                                im_services = rt_services
                                                im_account = rt_poaccount
                                                im_toservices = ls_toservices
                                                         ).
          me->complete_order(
            EXPORTING
              im_account    = rt_poaccount
              im_toservices = ls_deep_entity-toservices[ 1 ]
          ).

        ELSE.




          SPLIT ls_deep_entity-po_numbers_mass_posting AT '|' INTO TABLE it_po_number .
          REFRESH: rt_return, rt_poitem, rt_poaccount, rt_poaddrdelivery, rt_poschedule, rt_services.

*      DESCRIBE TABLE it_po_number LINES DATA(nr_of_po).
          DATA(lv_amount) = ls_deep_entity-toservices[ 1 ]-amount.

          LOOP AT it_po_number INTO DATA(ls_po_number) FROM 1 TO lv_amount.
*            IF sy-tabix > lv_amount .
*              EXIT.
*            ENDIF.

            CALL FUNCTION 'BAPI_PO_GETDETAIL1'
              EXPORTING
                purchaseorder      = it_po_number[ 1 ]-po_number
                account_assignment = 'X'
                services           = 'X'
              IMPORTING
                poheader           = is_poheader
              TABLES
                return             = rt_return
                poitem             = rt_poitem
                poaccount          = rt_poaccount
                poaddrdelivery     = rt_poaddrdelivery
                poschedule         = rt_poschedule
                poservices         = rt_services.

            me->create_ses_mass_posting( EXPORTING im_deep_entity = ls_deep_entity
                                      im_poitem  = rt_poitem
                                      im_services = rt_services
                                      im_account = rt_poaccount
                                      im_po_number = ls_po_number-po_number
                                            ).

            me->change_characteristics( EXPORTING im_deep_entity = ls_deep_entity
                                                  im_poitem = rt_poitem
                                                  im_services = rt_services
                                                  im_account = rt_poaccount
                                                  im_toservices = ls_deep_entity-toservices[ 1 ]
                                                           ).
            me->complete_order(
              EXPORTING
                im_account    = rt_poaccount
                im_toservices = ls_toservices
            ).

          ENDLOOP.
        ENDIF.
*    me->

*    me->store_attachment( ).
*    me->release_entrysheet( ).
*    me->post_good_receipt( EXPORTING im_deep_entity = ls_deep_entity
*                                     im_poitem = rt_poitem ).

        copy_data_to_ref(
          EXPORTING
            is_data = ls_deep_entity
          CHANGING
            cr_data = er_deep_entity
        ).


      CATCH    /iwbep/cx_mgw_busi_exception.
        lx_message_container = me->mo_context->get_message_container( ).
        lx_message_container->add_message_text_only(
         EXPORTING
           iv_msg_type = 'E'
           iv_msg_text = 'Beim Schreiben des Service Entry Sheets ist ein Fehler aufgetreten.'
        ).

        RAISE EXCEPTION TYPE /iwbep/cx_mgw_busi_exception
          EXPORTING
            message_container = lx_message_container.

    ENDTRY.

  ENDMETHOD.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Protected Method Z_CL_MM_SES_ENERGY_DPC_EXT->ADAPT_PO_POSITION
* +-------------------------------------------------------------------------------------------------+
* | [--->] IT_ITEMS                       TYPE        T_PO_ITEMS
* | [--->] IV_ITEMNR                      TYPE        EBELP
* | [<-()] RV_ITEM_NR                     TYPE        I
* +--------------------------------------------------------------------------------------</SIGNATURE>
  method ADAPT_PO_POSITION.
    rv_item_nr = iv_itemnr.
  endmethod.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Protected Method Z_CL_MM_SES_ENERGY_DPC_EXT->AVAILABLESERVICE_GET_ENTITYSET
* +-------------------------------------------------------------------------------------------------+
* | [--->] IV_ENTITY_NAME                 TYPE        STRING
* | [--->] IV_ENTITY_SET_NAME             TYPE        STRING
* | [--->] IV_SOURCE_NAME                 TYPE        STRING
* | [--->] IT_FILTER_SELECT_OPTIONS       TYPE        /IWBEP/T_MGW_SELECT_OPTION
* | [--->] IS_PAGING                      TYPE        /IWBEP/S_MGW_PAGING
* | [--->] IT_KEY_TAB                     TYPE        /IWBEP/T_MGW_NAME_VALUE_PAIR
* | [--->] IT_NAVIGATION_PATH             TYPE        /IWBEP/T_MGW_NAVIGATION_PATH
* | [--->] IT_ORDER                       TYPE        /IWBEP/T_MGW_SORTING_ORDER
* | [--->] IV_FILTER_STRING               TYPE        STRING
* | [--->] IV_SEARCH_STRING               TYPE        STRING
* | [--->] IO_TECH_REQUEST_CONTEXT        TYPE REF TO /IWBEP/IF_MGW_REQ_ENTITYSET(optional)
* | [<---] ET_ENTITYSET                   TYPE        Z_CL_MM_SES_BASE_MPC=>TT_AVAILABLESERVICES
* | [<---] ES_RESPONSE_CONTEXT            TYPE        /IWBEP/IF_MGW_APPL_SRV_RUNTIME=>TY_S_MGW_RESPONSE_CONTEXT
* | [!CX!] /IWBEP/CX_MGW_BUSI_EXCEPTION
* | [!CX!] /IWBEP/CX_MGW_TECH_EXCEPTION
* +--------------------------------------------------------------------------------------</SIGNATURE>
  METHOD availableservice_get_entityset.
    "Get the list of available services
    "Depending on the filters provided, different logics need to be implemented
    "- Only PO number filter (operator equals): Return base services for the given PO (request 9)
    "- Only replacement for service filter (operator equals): Return possible replacement services for the base service from the
    "  customizing (request 10)
    "- Vendor number and PO number filters (operator equals): Return additional services that can be added by the user (request 11 and 11.1)
    "  Note that service number and service text filters may optionally be passed as well (operation contains, then we want to search for
    "  services that match these search criteria)

    "Base service = Services defined for the PO item that are also part of the customizing table with the replacement base services
    "Additional services = Remaining services defined for the vendor it its service catalog (transactions ML33 to ML35)

    "For each service that matches the filter settings, return the following information:
    "- PO number and item position within the PO (only in case the service is a base service for a PO, request 9)
    "- Service number and Service short text
    "- Energy: The service number that this service is a replacement for (only if replacement for filter is set, request 10)
    "- Vendor number this service is allowed for
    "- Default amount (only important for base services, otherwise 0): The currently open amount for this service in the purchase order
    "- Unit: The default unit for this service, either from the PO or from the service catalog

    DATA: lr_servicenr          TYPE RANGE OF char20,
*            ev_purchaseorder  TYPE  bapimepoheader-po_number,
          lr_servicetext        TYPE RANGE OF char45,
          lr_ponumber           TYPE RANGE OF char20,
          lr_vendornumber       TYPE RANGE OF char20,
          lr_replacement        TYPE RANGE OF char20,
          ev_purchaseorder      TYPE  bapimepoheader-po_number,
          rt_return             TYPE TABLE OF  bapiret2,
          rt_poitem             TYPE TABLE OF  bapimepoitem,
          rt_poaddrdelivery     TYPE TABLE OF bapimepoaddrdelivery,
          rt_poschedule         TYPE TABLE OF  bapimeposchedule,
          rt_services           TYPE TABLE OF bapiesllc,
          is_poheader           TYPE bapimepoheader,
          lv_rep_service        TYPE  bapisrvpar-service,
          is_servicegeneraldata TYPE  bapisrv,
          lr_base_service       TYPE RANGE OF asnum,
          lr_plant              TYPE RANGE OF werks_d.
*          rt_return             TYPE  TABLE OF bapiret2.
    .
    DATA: ls_entityset LIKE LINE OF et_entityset.

    DATA: ls_filter LIKE LINE OF it_filter_select_options,
          ls_rep_service_filter TYPE /IWBEP/T_COD_SELECT_OPTIONS.

    "Get all specified filters
    TRY .
        ls_filter = it_filter_select_options[ property = 'ServiceNumber' ].
        lr_servicenr = VALUE #( FOR ls_options IN  ls_filter-select_options
                            ( sign = ls_options-sign
                              option = 'CP'
                              low = |*{ ls_options-low }*| )
                              ).
      CATCH cx_sy_itab_line_not_found.
    ENDTRY.
    CLEAR ls_filter.

    TRY .
        ls_filter = it_filter_select_options[ property = 'ServiceText' ].
        lr_servicetext = VALUE #( FOR ls_options IN  ls_filter-select_options
                            ( sign = ls_options-sign
                              option = 'CP'
                              low = |*{ ls_options-low }*| )
                              ).
      CATCH cx_sy_itab_line_not_found.
    ENDTRY.
    CLEAR ls_filter.

    TRY .
        ls_filter = it_filter_select_options[ property = 'PoNumber' ].
*        lr_ponumber = VALUE #( FOR ls_options IN  ls_filter-select_options
*                            ( sign = ls_options-sign
*                              option = 'EQ'
*                              low = |*{ ls_options-low }*| )
*                              ).
        ev_purchaseorder = ls_filter-select_options[ 1 ]-low .
      CATCH cx_sy_itab_line_not_found.
    ENDTRY.
    CLEAR:ls_filter.
    TRY .
        ls_filter = it_filter_select_options[ property = 'VendorNumber' ].
        lr_vendornumber = VALUE #( FOR ls_options IN  ls_filter-select_options
                            ( sign = ls_options-sign
                              option = 'CP'
                              low = |*{ ls_options-low }*| )
                              ).
      CATCH cx_sy_itab_line_not_found.
    ENDTRY.
    CLEAR:ls_filter.
    TRY .
        ls_filter = it_filter_select_options[ property = 'ReplacementForService' ].
*        lr_replacement = VALUE #( FOR ls_options IN  ls_filter-select_options
*                            ( sign = ls_options-sign
*                              option = 'EQ'
*                              low = |*{ ls_options-low }*| )
*                              ).
        ls_rep_service_filter = ls_filter-select_options.
        lv_rep_service = ls_filter-select_options[ 1 ]-low .
      CATCH cx_sy_itab_line_not_found.
    ENDTRY.
    CLEAR:ls_filter.


    IF ev_purchaseorder IS NOT INITIAL .

      CALL FUNCTION 'BAPI_PO_GETDETAIL1'
        EXPORTING
          purchaseorder  = ev_purchaseorder
          services       = 'X'
        IMPORTING
          poheader       = is_poheader
        TABLES
          return         = rt_return
          poitem         = rt_poitem
          poaddrdelivery = rt_poaddrdelivery
          poschedule     = rt_poschedule
          poservices     = rt_services.

      "When we have only PoNumber on filter
      " SES page: Get initially visible services (base service)
      IF lr_vendornumber IS  INITIAL.

        LOOP AT rt_poitem INTO DATA(ls_poitem) WHERE item_cat = '9' .
          ls_entityset-po_number = ev_purchaseorder.
          ls_entityset-po_position = ls_poitem-po_item.
          ls_entityset-vendor_number = is_poheader-vendor.
          TRY .
              DATA(ls_service) = rt_services[ pckg_no = ls_poitem-pckg_no  ].
              LOOP AT rt_services  INTO DATA(ls_service1) WHERE pckg_no = ls_service-subpckg_no.
                ls_entityset-service_number = ls_service1-service.
                ls_entityset-service_text = ls_service1-short_text.
                ls_entityset-amount = ls_service1-quantity.
                ls_entityset-unit = ls_service1-base_uom.
                APPEND ls_entityset TO et_entityset.
              ENDLOOP.
            CATCH  cx_sy_itab_line_not_found.
          ENDTRY.



        ENDLOOP.

        "SES page: Get additional services that can be added by the user
      ELSE.
        lr_base_service = VALUE #( FOR ls_services IN rt_services
                                  WHERE ( service IS NOT INITIAL )
                                    ( sign = 'E' "Exclude
                                      option = 'EQ'
                                      low = ls_services-service )
                                      ).
        lr_plant = VALUE #( FOR ls_poitems IN rt_poitem
                                    ( sign = 'I'
                                      option = 'EQ'
                                      low = ls_poitems-plant )
                                      ).

        SELECT a~srvpos, b~asktx FROM a097 AS a
          INNER JOIN  asmdt AS b
          ON a~srvpos = b~asnum
          INTO TABLE @DATA(lt_additional_services)
          WHERE a~ekorg = @is_poheader-purch_org
                  AND a~lifnr = @is_poheader-vendor
                  AND a~werks IN @lr_plant
                  AND a~srvpos IN @lr_base_service
                  AND ( b~asktx IN @lr_servicetext OR
                        a~srvpos IN @lr_servicenr )
                  AND b~spras = @sy-langu.

        IF sy-subrc NE 0.
          "Tobias Schießl, Fallback to use German language in case texts in sy-langu are not maintained
          SELECT a~srvpos, b~asktx FROM a097 AS a
            INNER JOIN  asmdt AS b
            ON a~srvpos = b~asnum
            INTO TABLE @lt_additional_services
            WHERE a~ekorg = @is_poheader-purch_org
                    AND a~lifnr = @is_poheader-vendor
                    AND a~werks IN @lr_plant
                    AND a~srvpos IN @lr_base_service
                    AND ( b~asktx IN @lr_servicetext OR
                          a~srvpos IN @lr_servicenr )
                    AND b~spras = 'D'.
        ENDIF.

        CHECK lt_additional_services IS NOT INITIAL.


        LOOP AT lt_additional_services INTO DATA(ls_add_data).
          CLEAR ls_entityset.
          CALL FUNCTION 'BAPI_SERVICE_GET_DETAIL'
            EXPORTING
              servicenumber      = ls_add_data-srvpos
            IMPORTING
              servicegeneraldata = is_servicegeneraldata
            TABLES
              return             = rt_return.
          ls_entityset-po_number = ev_purchaseorder.
          ls_entityset-service_number = ls_add_data-srvpos.
          ls_entityset-service_text = ls_add_data-asktx.
          ls_entityset-vendor_number = is_poheader-vendor.
          ls_entityset-unit   = is_servicegeneraldata-base_uom.
          APPEND ls_entityset TO et_entityset.

        ENDLOOP.


      ENDIF.
      "The service number that this service is a replacement for
    ELSEIF lv_rep_service IS NOT INITIAL.

      CALL FUNCTION 'CONVERSION_EXIT_ALPHA_INPUT'
        EXPORTING
          input  = lv_rep_service
        IMPORTING
          output = lv_rep_service.

      SELECT * FROM zmm_ses_ser_r
        INTO TABLE @DATA(lt_zmm_ses_ser_r)
        WHERE bsid IN @ls_rep_service_filter.
        "WHERE bsid  EQ @lv_rep_service.

      CHECK lt_zmm_ses_ser_r IS NOT INITIAL.

      "  Vendor number this service is allowed for
*      SELECT lifnr , srvpos FROM a097
*        INTO TABLE @DATA(lt_allowed_vendor)
*        FOR ALL ENTRIES IN @lt_zmm_ses_ser_r
*        WHERE srvpos = @lt_zmm_ses_ser_r-rsid.



      LOOP AT lt_zmm_ses_ser_r INTO DATA(ls_replacement_services).
        CLEAR ls_entityset.

        "Get short text for the service
        CALL FUNCTION 'BAPI_SERVICE_GET_DETAIL'
          EXPORTING
            servicenumber      = ls_replacement_services-rsid
          IMPORTING
            servicegeneraldata = is_servicegeneraldata
          TABLES
            return             = rt_return.

        ls_entityset-service_number = ls_replacement_services-rsid.
        ls_entityset-service_text = is_servicegeneraldata-short_text.
        ls_entityset-replacement_for_service = lv_rep_service.
*        LOOP AT lt_allowed_vendor  INTO DATA(ls_allowed_vendor)
*          WHERE srvpos = ls_replacement_services-rsid.
*          ls_entityset-vendor_number = ls_allowed_vendor-lifnr.
*
*        ENDLOOP.
        APPEND ls_entityset TO et_entityset.
      ENDLOOP.
    ENDIF.




  ENDMETHOD.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Private Method Z_CL_MM_SES_ENERGY_DPC_EXT->CHANGE_CHARACTERISTICS
* +-------------------------------------------------------------------------------------------------+
* | [--->] IM_DEEP_ENTITY                 TYPE        ZMM_SES_DEEP_ENTITY_S
* | [--->] IM_POITEM                      TYPE        BAPIMEPOITEM_TP
* | [--->] IM_SERVICES                    TYPE        BAPIESLLC_TP
* | [--->] IM_ACCOUNT                     TYPE        BAPIMEPOACCOUNT_TP
* | [--->] IM_TOSERVICES                  TYPE        ZMM_SES_SERVICE_S
* | [!CX!] /IWBEP/CX_MGW_BUSI_EXCEPTION
* +--------------------------------------------------------------------------------------</SIGNATURE>
  METHOD change_characteristics.
  "Characteristic --- Description --- Value to set
  "ZBHV_LB_ABW_DAT --- Date of last cleaning --- service date in case any service with the flag "cleaning"
  "is contained in the SES (based on the customizing table for services, see task 16)
  "ZBHV_LB_ANSTR_DAT --- Date of last painting --- service date in case any service with the flag "painting"
  "is contained in the SES (based on the customizing table for services, see task 16)
  "ZBHV_LB_FARBE --- Current color --- Color mapped to the ID of the base service
  "(based on the customizing table for services, see task 16)
  "ZBHV_LB_GEWAEHR_DAT --- End of warranty --- service date plus 2 years
  "(end of the year, so if the service date is 13.09.2021, the end of warranty is 31.12.2023)
  "ZBHV_LB_KRED_MASSN --- Creditor of the latest action --- Creditor from the PO

    DATA: lt_allocvaluesnum  TYPE TABLE OF bapi1003_alloc_values_num,
          lt_allocvalueschar TYPE TABLE OF  bapi1003_alloc_values_char,
          lt_allocvaluescurr TYPE  TABLE OF bapi1003_alloc_values_curr,
          lt_return          TYPE TABLE OF   bapiret2.

    DATA(lv_asset) = im_account[ po_item = im_toservices-po_position ]-asset_no.
    DATA(lv_order) = im_account[ asset_no = lv_asset ]-orderid.

    DATA(lt_toservices) = im_deep_entity-toservices.
    DATA(pck_no) = im_poitem[ 1 ]-pckg_no.
    DATA(sub_no) = im_services[ pckg_no = pck_no ]-subpckg_no.
    DATA(lv_base_service) = im_services[ pckg_no = pck_no ]-service. "base service

    DATA lr_service TYPE RANGE OF asnum.

    DATA: lv_objectkey   TYPE objnum,
          lv_objecttable TYPE tabelle VALUE 'EQUI',
          lv_classnum    TYPE klasse_d VALUE 'ZBHV_LB_ANSTRICH',
          lv_classtype   TYPE klassenart VALUE '002',
          lv_flag        TYPE abap_bool VALUE 'X'.

    CONSTANTS: lc_zbhv_lb_abw_dat     TYPE atnam VALUE 'ZBHV_LB_ABW_DAT',
               lc_zbhv_lb_anstr_dat   TYPE atnam VALUE 'ZBHV_LB_ANSTR_DAT',
               lc_zbhv_lb_farbe       TYPE atnam VALUE 'ZBHV_LB_FARBE',
               lc_zbhv_lb_gewaehr_dat TYPE atnam VALUE 'ZBHV_LB_GEWAEHR_DAT',
               lc_zbhv_lb_kred_massn  TYPE atnam VALUE 'ZBHV_LB_KRED_MASSN'.

    FIELD-SYMBOLS: <fs_num>  LIKE LINE OF lt_allocvaluesnum,
*                   <fs_obj>  TYPE any,
                   <fs_char> LIKE LINE OF lt_allocvalueschar.

    SELECT SINGLE equnr FROM afih INTO @DATA(lv_equi) WHERE aufnr = @lv_order.
    CHECK lv_equi IS NOT INITIAL.
    lv_objectkey = CONV objnum( lv_equi ).

    CALL FUNCTION 'BAPI_OBJCL_GETDETAIL'
      EXPORTING
        objectkey        = lv_objectkey
        objecttable      = lv_objecttable
        classnum         = lv_classnum
        classtype        = lv_classtype
        keydate          = sy-datum
        unvaluated_chars = lv_flag
        language         = sy-langu
      TABLES
        allocvaluesnum   = lt_allocvaluesnum
        allocvalueschar  = lt_allocvalueschar
        allocvaluescurr  = lt_allocvaluescurr
        return           = lt_return.

    lr_service = VALUE #( FOR ls_services IN lt_toservices ( sign = 'I'
                                                            option = 'EQ'
                                                               low = ls_services-service_number ) ).

    IF NOT line_exists( lr_service[ low = im_toservices-service_number ] ).
      APPEND VALUE #( sign = 'I'  option = 'EQ' low = im_toservices-service_number ) TO lr_service.
    ENDIF.

    SELECT  *   FROM zmm_ses_ser_c
                INTO TABLE @DATA(lt_zmm_ses_ser_c)
                WHERE sid IN @lr_service.

    IF line_exists( lt_zmm_ses_ser_c[ clean = abap_true ] ).

      UNASSIGN <fs_num>.
      READ TABLE lt_allocvaluesnum  WITH KEY charact = lc_zbhv_lb_abw_dat ASSIGNING <fs_num> .
      IF <fs_num> IS  ASSIGNED.
        <fs_num>-value_from  =  im_deep_entity-service_date.
      ENDIF.
    ENDIF.

    IF line_exists( lt_zmm_ses_ser_c[ paint = abap_true ] ).

      UNASSIGN <fs_num>.
      READ TABLE lt_allocvaluesnum WITH KEY charact = lc_zbhv_lb_anstr_dat ASSIGNING <fs_num>.
      IF <fs_num> IS  ASSIGNED.
        <fs_num>-value_from = im_deep_entity-service_date.
      ENDIF.
    ENDIF.


    UNASSIGN <fs_char>.
    READ TABLE lt_allocvalueschar WITH KEY charact = lc_zbhv_lb_farbe ASSIGNING <fs_char>.
    IF <fs_char> IS  ASSIGNED.
      TRY .
          <fs_char>-value_char = lt_zmm_ses_ser_c[ sid = lv_base_service ]-color.
        CATCH  cx_sy_itab_line_not_found.
      ENDTRY.
    ENDIF.


    UNASSIGN <fs_num>.
    DATA(lv_year) = im_deep_entity-service_date(4) + 2.
    READ TABLE lt_allocvaluesnum WITH KEY charact = lc_zbhv_lb_gewaehr_dat  ASSIGNING <fs_num>.
    IF <fs_num> IS ASSIGNED.
      <fs_num>-value_from  = |{ lv_year }1231|.
    ENDIF.


    UNASSIGN <fs_num>.
    READ TABLE lt_allocvaluesnum WITH KEY charact = lc_zbhv_lb_kred_massn ASSIGNING <fs_num>.
    IF <fs_num> IS ASSIGNED.
      <fs_num>-value_from  = im_deep_entity-vendor_sheet_number.
    ENDIF.


    CALL FUNCTION 'BAPI_OBJCL_CHANGE'
      EXPORTING
        objectkey          = lv_objectkey
        objecttable        = lv_objecttable
        classnum           = lv_classnum
        classtype          = lv_classtype
        keydate            = sy-datum
      TABLES
        allocvaluesnumnew  = lt_allocvaluesnum
        allocvaluescharnew = lt_allocvalueschar
        allocvaluescurrnew = lt_allocvaluescurr
        return             = lt_return.

    IF line_exists( lt_return[ type = 'E' ] ).

      DATA(lr_msg_cont) = /iwbep/cl_mgw_msg_container=>get_mgw_msg_container( ).


      lr_msg_cont->add_messages_from_bapi(
        EXPORTING
          it_bapi_messages          = lt_return    " Return parameter table
      ).
      RAISE EXCEPTION TYPE /iwbep/cx_mgw_busi_exception
        EXPORTING
          message_container = lr_msg_cont.
    ENDIF.


  ENDMETHOD.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Private Method Z_CL_MM_SES_ENERGY_DPC_EXT->COMPLETE_ORDER
* +-------------------------------------------------------------------------------------------------+
* | [--->] IM_ACCOUNT                     TYPE        BAPIMEPOACCOUNT_TP
* | [--->] IM_TOSERVICES                  TYPE        ZMM_SES_SERVICE_S
* | [!CX!] /IWBEP/CX_MGW_BUSI_EXCEPTION
* +--------------------------------------------------------------------------------------</SIGNATURE>
  METHOD complete_order.
    TRY.
        DATA(lv_asset) = im_account[ po_item = '00010' ]-asset_no.
        DATA(lv_order) = im_account[ asset_no = lv_asset ]-orderid.
        DATA(lv_funcloc) = im_account[ orderid = lv_order ]-func_area_long.

        DATA: lt_methods TYPE TABLE OF bapi_alm_order_method,
              lt_header  TYPE TABLE OF  bapi_alm_order_headers_i,
              lt_return  TYPE TABLE OF bapiret2.


        APPEND VALUE #( refnumber = '00001'           objecttype = 'HEADER'
                        method = 'TECHNICALCOMPLETE'  objectkey = lv_order
                      ) TO lt_methods.

        APPEND VALUE #( refnumber = '00001'           objecttype = ' '
                        method = 'SAVE'               objectkey = lv_order
                      ) TO lt_methods.

        APPEND VALUE #( orderid = lv_order            start_date = sy-datum
                        basicstart = sy-uzeit         funct_loc = lv_funcloc
                      ) TO lt_header.

        CALL FUNCTION 'BAPI_ALM_ORDER_MAINTAIN'
          TABLES
            it_methods = lt_methods
            it_header  = lt_header
            return     = lt_return.

        IF line_exists( lt_return[ type = 'E' ] ).

          DATA(lr_msg_cont) = /iwbep/cl_mgw_msg_container=>get_mgw_msg_container( ).


          lr_msg_cont->add_messages_from_bapi(
            EXPORTING
              it_bapi_messages          = lt_return    " Return parameter table
          ).
          RAISE EXCEPTION TYPE /iwbep/cx_mgw_busi_exception
            EXPORTING
              message_container = lr_msg_cont.

        ELSE.
          CALL FUNCTION 'BAPI_TRANSACTION_COMMIT'
            EXPORTING
              wait = 'X'.
          WAIT UP TO 2 SECONDS.
        ENDIF.

      CATCH  cx_sy_itab_line_not_found.
    ENDTRY.

  ENDMETHOD.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Protected Method Z_CL_MM_SES_ENERGY_DPC_EXT->CREATE_SES
* +-------------------------------------------------------------------------------------------------+
* | [--->] IM_DEEP_ENTITY                 TYPE        ZMM_SES_DEEP_ENTITY_S
* | [--->] IM_POITEM                      TYPE        BAPIMEPOITEM_TP
* | [--->] IM_SERVICES                    TYPE        BAPIESLLC_TP
* | [--->] IM_ACCOUNT                     TYPE        BAPIMEPOACCOUNT_TP
* | [--->] IM_AUTO_RELEASE                TYPE        ABAP_BOOL(optional)
* | [<-()] RV_SHEET_NUMBER                TYPE        LBLNI
* | [!CX!] /IWBEP/CX_MGW_BUSI_EXCEPTION
* +--------------------------------------------------------------------------------------</SIGNATURE>
    METHOD create_ses.

      DATA: ls_entrysheetservice           TYPE bapiesllc,
            ls_entrysheetservice1          TYPE bapiesllc,
            lt_entrysheetservice           LIKE TABLE OF ls_entrysheetservice,
            lt_return                      TYPE TABLE OF bapiret2,
            lt_entrysheetaccountassignment TYPE TABLE OF bapiesknc,
            ls_entrysheetaccountassignment TYPE bapiesknc,
            lt_entrysheetheadertext        TYPE TABLE OF bapiessrtx,
            lt_entrysheetservicestexts     TYPE TABLE OF bapieslltx,
            lt_entrysheetsrvaccassvalues   TYPE TABLE OF bapiesklc,
            ls_entrysheetheader            TYPE bapiessrc,
            lv_testrun                     TYPE bapi2091-testrun,
            lv_entrysheet                  TYPE bapiessr-sheet_no,
            lv_flag_accept                 TYPE abap_bool,
            lr_service                     TYPE RANGE OF asnum.
      TRY.
          DATA(lt_toservices) = im_deep_entity-toservices.

          DATA(pck_no) = im_poitem[ 1 ]-pckg_no.
          DATA(sub_no) = im_services[ pckg_no = pck_no ]-subpckg_no.
          DATA(ls_base_service) = im_services[ pckg_no = sub_no ]. "base service
          DESCRIBE TABLE lt_toservices LINES DATA(lv_nr_of_services).

          DATA(ls_toservices) = lt_toservices[ is_base_service = 'X' ].

          IF line_exists( lt_toservices[   service_number = ls_base_service-service ] ).
            "Base service was not changed and no additional services were maintained - release SES
            IF lv_nr_of_services NE 1.

              lr_service = VALUE #( FOR ls_services IN lt_toservices
                                         WHERE ( service_number NE ls_base_service-service )
                                                  ( sign = 'I'
                                                    option = 'EQ'
                                                    low = ls_services-service_number )
                                                    ).

              SELECT SINGLE *  FROM zmm_ses_ser_c
                INTO @DATA(ls_zmm_ses_ser_c)
                WHERE arel NE 'X'
                AND sid IN @lr_service.
              IF ls_zmm_ses_ser_c IS INITIAL.
                lv_flag_accept = 'X'.

              ENDIF.

            ENDIF.


          ELSE.

            IF lv_nr_of_services = 1.

              SELECT SINGLE arel FROM zmm_ses_ser_r
                INTO @lv_flag_accept
                WHERE bsid = @ls_base_service-line_no
                AND  rsid = @ls_toservices-service_number.


            ELSE.

              lr_service = VALUE #( FOR ls_services IN lt_toservices
                                         WHERE ( service_number NE ls_toservices-service_number )
                                                  ( sign = 'I'
                                                    option = 'EQ'
                                                    low = ls_services-service_number )
                                                    ).

              SELECT SINGLE arel FROM zmm_ses_ser_r
                          INTO @DATA(lv_arel)
                          WHERE bsid = @ls_base_service-line_no
                          AND rsid = @ls_toservices-service_number.

              SELECT SINGLE *  FROM zmm_ses_ser_c
                INTO CORRESPONDING FIELDS OF @ls_zmm_ses_ser_c
                WHERE arel NE 'X' AND
                sid IN @lr_service.
              IF ls_zmm_ses_ser_c IS INITIAL AND lv_arel = 'X'.
                lv_flag_accept = 'X'.
              ENDIF.
            ENDIF.
          ENDIF.

          fill_entrysheet_header( EXPORTING   im_flag_acceptance  = lv_flag_accept
                                              im_pck_no           = pck_no
                                              im_services         = ls_toservices
                                              im_fin_entry        = abap_true
                                  CHANGING    ls_entrysheetheader = ls_entrysheetheader ).
          DATA(ls_service2) = im_services[ pckg_no = pck_no ].
          MOVE-CORRESPONDING ls_service2 TO ls_entrysheetservice.
          APPEND ls_entrysheetservice  TO lt_entrysheetservice.
          CLEAR ls_entrysheetservice.
          fill_entrysheet_service( EXPORTING  im_services           = ls_base_service
                                              im_toservices         = lt_toservices
                                   CHANGING   lt_entrysheetservice  = lt_entrysheetservice ).

          DATA(ls_account) = im_account[ po_item = ls_toservices-po_position ].
          MOVE-CORRESPONDING ls_account TO ls_entrysheetaccountassignment.
          APPEND ls_entrysheetaccountassignment TO lt_entrysheetaccountassignment.

*      LOOP AT lt_entrysheetservice ASSIGNING FIELD-SYMBOL(<ls_entrysheetservice>).
*        CLEAR: <ls_entrysheetservice>-pln_pckg, <ls_entrysheetservice>-pln_line.
*      ENDLOOP.

          CALL FUNCTION 'BAPI_ENTRYSHEET_CREATE'
            EXPORTING
              entrysheetheader            = ls_entrysheetheader
              testrun                     = lv_testrun
            IMPORTING
              entrysheet                  = lv_entrysheet
            TABLES
              entrysheetaccountassignment = lt_entrysheetaccountassignment
              entrysheetservices          = lt_entrysheetservice
              entrysheetsrvaccassvalues   = lt_entrysheetsrvaccassvalues
              return                      = lt_return
              entrysheetservicestexts     = lt_entrysheetservicestexts
              entrysheetheadertext        = lt_entrysheetheadertext.

          IF line_exists( lt_return[ type = 'E' ] ).

            DATA(lr_msg_cont) = /iwbep/cl_mgw_msg_container=>get_mgw_msg_container( ).


            lr_msg_cont->add_messages_from_bapi(
              EXPORTING
                it_bapi_messages          = lt_return    " Return parameter table
            ).
            RAISE EXCEPTION TYPE /iwbep/cx_mgw_busi_exception
              EXPORTING
                message_container = lr_msg_cont.
          ENDIF.

          CLEAR ls_entrysheetheader.
          REFRESH lt_entrysheetservice.
        CATCH  cx_sy_itab_line_not_found.
      ENDTRY.
    ENDMETHOD.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Private Method Z_CL_MM_SES_ENERGY_DPC_EXT->CREATE_SES_MASS_POSTING
* +-------------------------------------------------------------------------------------------------+
* | [--->] IM_DEEP_ENTITY                 TYPE        ZMM_SES_DEEP_ENTITY_S
* | [--->] IM_POITEM                      TYPE        BAPIMEPOITEM_TP
* | [--->] IM_SERVICES                    TYPE        BAPIESLLC_TP
* | [--->] IM_ACCOUNT                     TYPE        BAPIMEPOACCOUNT_TP
* | [--->] IM_PO_NUMBER                   TYPE        VBELN
* | [!CX!] /IWBEP/CX_MGW_BUSI_EXCEPTION
* +--------------------------------------------------------------------------------------</SIGNATURE>
    METHOD create_ses_mass_posting.

      DATA: ls_entrysheetservice           TYPE bapiesllc,
            ls_entrysheetservice1          TYPE bapiesllc,
            lt_entrysheetservice           LIKE TABLE OF ls_entrysheetservice,
            lt_return                      TYPE TABLE OF bapiret2,
            lt_entrysheetaccountassignment TYPE TABLE OF bapiesknc,
            ls_entrysheetaccountassignment TYPE bapiesknc,
            lt_entrysheetheadertext        TYPE TABLE OF bapiessrtx,
            lt_entrysheetservicestexts     TYPE TABLE OF bapieslltx,
            lt_entrysheetsrvaccassvalues   TYPE TABLE OF bapiesklc,
            ls_entrysheetheader            TYPE bapiessrc,
            lv_testrun                     TYPE bapi2091-testrun,
            lv_entrysheet                  TYPE bapiessr-sheet_no,
            lv_flag_accept                 TYPE abap_bool,
            lr_service                     TYPE RANGE OF asnum.
      TRY.
          DATA(lt_toservices) = im_deep_entity-toservices.
          lt_toservices[ 1 ]-amount = 1.
          DATA(ls_poitem) = im_poitem[ 1 ].
          DATA(sub_no) = im_services[ pckg_no = ls_poitem-pckg_no ]-subpckg_no.
          DATA(ls_base_service) = im_services[ pckg_no = sub_no ]. "base service
          DATA(ls_toservices) = lt_toservices[ 1 ].

          ls_toservices-po_number = im_po_number.
          ls_toservices-po_position = '00010'.
          fill_entrysheet_header( EXPORTING im_flag_acceptance = 'X'
                                            im_pck_no          = ls_poitem-pckg_no
                                            im_services        = ls_toservices
                                            im_fin_entry           = 'X'
                                  CHANGING ls_entrysheetheader = ls_entrysheetheader ).

          DATA(ls_service2) = im_services[ pckg_no = ls_poitem-pckg_no ].
          MOVE-CORRESPONDING ls_service2 TO ls_entrysheetservice.
          APPEND ls_entrysheetservice  TO lt_entrysheetservice.
          CLEAR ls_entrysheetservice.
          fill_entrysheet_service( EXPORTING im_services         = ls_base_service
                                             im_toservices = lt_toservices
                                   CHANGING lt_entrysheetservice = lt_entrysheetservice ).

          DATA(ls_account) = im_account[ po_item = ls_poitem-po_item ].
          MOVE-CORRESPONDING ls_account TO ls_entrysheetaccountassignment.
          APPEND ls_entrysheetaccountassignment TO lt_entrysheetaccountassignment.

          CALL FUNCTION 'BAPI_ENTRYSHEET_CREATE'
            EXPORTING
              entrysheetheader            = ls_entrysheetheader
              testrun                     = lv_testrun
            IMPORTING
              entrysheet                  = lv_entrysheet
            TABLES
              entrysheetaccountassignment = lt_entrysheetaccountassignment
              entrysheetservices          = lt_entrysheetservice
              entrysheetsrvaccassvalues   = lt_entrysheetsrvaccassvalues
              return                      = lt_return
              entrysheetservicestexts     = lt_entrysheetservicestexts
              entrysheetheadertext        = lt_entrysheetheadertext.

          IF line_exists( lt_return[ type = 'E' ] ).

            DATA(lr_msg_cont) = /iwbep/cl_mgw_msg_container=>get_mgw_msg_container( ).

            lr_msg_cont->add_messages_from_bapi(
              EXPORTING
                it_bapi_messages          = lt_return    " Return parameter table
            ).
            RAISE EXCEPTION TYPE /iwbep/cx_mgw_busi_exception
              EXPORTING
                message_container = lr_msg_cont.
          ENDIF.
          CLEAR ls_entrysheetheader.
          REFRESH lt_entrysheetservice.
        CATCH  cx_sy_itab_line_not_found.
      ENDTRY.
    ENDMETHOD.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Private Method Z_CL_MM_SES_ENERGY_DPC_EXT->FILL_ENTRYSHEET_SERVICE
* +-------------------------------------------------------------------------------------------------+
* | [--->] IM_SERVICES                    TYPE        BAPIESLLC
* | [--->] IM_TOSERVICES                  TYPE        ZMM_SES_SERVICE_T
* | [<-->] LT_ENTRYSHEETSERVICE           TYPE        BAPIESLLC_TP
* +--------------------------------------------------------------------------------------</SIGNATURE>
  METHOD fill_entrysheet_service.
    DATA ls_entrysheetservice TYPE bapiesllc.

    LOOP AT im_toservices INTO DATA(ls_services).
      CLEAR ls_entrysheetservice.
      MOVE-CORRESPONDING im_services TO ls_entrysheetservice.
      ls_entrysheetservice-service = ls_services-service_number.
      ls_entrysheetservice-quantity = ls_services-amount.
      ls_entrysheetservice-base_uom  = ls_services-unit.
      ls_entrysheetservice-short_text  = ls_services-service_text.
      ls_entrysheetservice-line_no = ls_services-service_position.
      CLEAR:     ls_entrysheetservice-pln_pckg, ls_entrysheetservice-pln_line.
      APPEND ls_entrysheetservice TO lt_entrysheetservice.
    ENDLOOP.





  ENDMETHOD.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Protected Method Z_CL_MM_SES_ENERGY_DPC_EXT->GET_EKGRP
* +-------------------------------------------------------------------------------------------------+
* | [<-()] RV_EKGRP                       TYPE        EKGRP
* +--------------------------------------------------------------------------------------</SIGNATURE>
  METHOD get_ekgrp.
    SELECT SINGLE cvalue FROM zmm_ses_cust
      INTO rv_ekgrp
      WHERE ckey EQ 'EkGroupEnergie'.
  ENDMETHOD.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Protected Method Z_CL_MM_SES_ENERGY_DPC_EXT->GET_EKORG
* +-------------------------------------------------------------------------------------------------+
* | [<-()] RV_EKORG                       TYPE        EKORG
* +--------------------------------------------------------------------------------------</SIGNATURE>
  METHOD get_ekorg.
    SELECT SINGLE cvalue FROM zmm_ses_cust
      INTO rv_ekorg
      WHERE ckey EQ 'EkOrgEnergie'.
  ENDMETHOD.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Protected Method Z_CL_MM_SES_ENERGY_DPC_EXT->PURCHASEORDEROVE_GET_ENTITYSET
* +-------------------------------------------------------------------------------------------------+
* | [--->] IV_ENTITY_NAME                 TYPE        STRING
* | [--->] IV_ENTITY_SET_NAME             TYPE        STRING
* | [--->] IV_SOURCE_NAME                 TYPE        STRING
* | [--->] IT_FILTER_SELECT_OPTIONS       TYPE        /IWBEP/T_MGW_SELECT_OPTION
* | [--->] IS_PAGING                      TYPE        /IWBEP/S_MGW_PAGING
* | [--->] IT_KEY_TAB                     TYPE        /IWBEP/T_MGW_NAME_VALUE_PAIR
* | [--->] IT_NAVIGATION_PATH             TYPE        /IWBEP/T_MGW_NAVIGATION_PATH
* | [--->] IT_ORDER                       TYPE        /IWBEP/T_MGW_SORTING_ORDER
* | [--->] IV_FILTER_STRING               TYPE        STRING
* | [--->] IV_SEARCH_STRING               TYPE        STRING
* | [--->] IO_TECH_REQUEST_CONTEXT        TYPE REF TO /IWBEP/IF_MGW_REQ_ENTITYSET(optional)
* | [<---] ET_ENTITYSET                   TYPE        Z_CL_MM_SES_BASE_MPC=>TT_PURCHASEORDEROVERVIEW
* | [<---] ES_RESPONSE_CONTEXT            TYPE        /IWBEP/IF_MGW_APPL_SRV_RUNTIME=>TY_S_MGW_RESPONSE_CONTEXT
* | [!CX!] /IWBEP/CX_MGW_BUSI_EXCEPTION
* | [!CX!] /IWBEP/CX_MGW_TECH_EXCEPTION
* +--------------------------------------------------------------------------------------</SIGNATURE>
  METHOD purchaseorderove_get_entityset.
    "The data returned is a combination of the purchase order head and position data
    "Therefore, check the corresponding GET_ENTITY method for purchase order in the base service and GET_ENTITYSET method
    "for purchase order positions in this child service

    "No filters need to be considered here (only return purchase orders with at least one incomplete item)
    "However, you still need to check if the request is executed by a vendor by checking the user parameter LIF
    "If so, only return purchase orders that are assigned to the vendor currently logged in
    "See the GET_ENTITYSET method for purchase orders in the base service therefore

    DATA: lv_username       TYPE sy-uname,
          lt_user_return    TYPE TABLE OF bapiret2,
          lt_user_parms     TYPE TABLE OF bapiparam,
          lv_user_lif_parm  TYPE bapiparam,
          lt_posover_return TYPE z_cl_mm_ses_base_mpc=>tt_purchaseorderoverview,
          lv_posover_item   TYPE z_cl_mm_ses_base_mpc=>ts_purchaseorderoverview,
          lr_ekorg          TYPE RANGE OF ekorg,
          lr_ekgrp          TYPE RANGE OF ekgrp.

    DATA: ls_filter         LIKE LINE OF it_filter_select_options,
          lr_ponumber       TYPE RANGE OF char20,
          lr_servicenumber  TYPE RANGE OF char20.

    lv_username = sy-uname.

    CALL FUNCTION 'BAPI_USER_GET_DETAIL'
      EXPORTING
        username  = lv_username             " User Name
      TABLES
        parameter = lt_user_parms                  " Table with User Parameters
        return    = lt_user_return.                 " Return Structure

    READ TABLE lt_user_parms INTO lv_user_lif_parm WITH KEY parid = 'LIF'.

    TYPES: tr_user_supplnr TYPE RANGE OF ekko-lifnr,
           BEGIN OF ls_poitem,                " General return information
             po_number  TYPE ekko-ebeln,
             po_item    TYPE ekpo-ebelp,
             supplier   TYPE lifnr,
             cdate      TYPE aedat,
             amount     TYPE bstmg,
             unit       TYPE meins,
             aufnr      TYPE aufnr,
             deldate    TYPE eindt,
             sub_packno TYPE packno,
           END OF ls_poitem,
           BEGIN OF ls_suppl_name,            " suplier number and name
             lifnr TYPE lifnr,
             name  TYPE name1,
           END OF ls_suppl_name,
           BEGIN OF ls_aufnr_base,
             aufnr     TYPE aufnr,
             client_id TYPE kunnr,
             equ_id    TYPE equnr,
           END OF ls_aufnr_base,
           BEGIN OF ls_client_info,
             client_id TYPE kunnr,
             name      TYPE name1_gp,
             street    TYPE stras_gp,
             zip       TYPE pstlz,
             city      TYPE ort01_gp,
             contact   TYPE telf1,
           END OF ls_client_info,
           BEGIN OF ls_equi_info,
             equi_id       TYPE equnr,
             serial_number TYPE gernr,
             name          TYPE ad_name1,
             street        TYPE ad_street,
             zip           TYPE ad_pstcd1,
             city          TYPE ad_city1,
             contact       TYPE ad_tlnmbr1,
           END OF ls_equi_info,
           BEGIN OF ls_equi_notes,
             equi_id TYPE equnr,
             note    TYPE atwrt,
           END OF ls_equi_notes,
           BEGIN OF ls_packno_sinfo,
             packno         TYPE packno,
             service_number TYPE asnum,
             service_text   TYPE sh_text1,
           END OF ls_packno_sinfo,
           tr_suppl  TYPE RANGE OF lifnr,      " range table for all suppliers
           tr_aufnr  TYPE RANGE OF aufnr,
           tr_kunnr  TYPE RANGE OF kunnr,
           tr_equi   TYPE RANGE OF equnr,
           tr_packno TYPE RANGE OF packno.

    DATA: lt_user_suppl      TYPE tr_user_supplnr,
          lv_wa_user_suppl   TYPE LINE OF tr_user_supplnr,
          lt_po_temp         TYPE TABLE OF ls_poitem,
          lv_po_temp         TYPE ls_poitem,
          lv_aufnr_info_temp TYPE ls_aufnr_base,
          lt_suppl           TYPE tr_suppl,
          lv_wa_suppl        TYPE LINE OF tr_suppl,
          lt_suppl_name      TYPE TABLE OF ls_suppl_name,
          lt_aufnr           TYPE tr_aufnr,
          lv_wa_aufnr        TYPE LINE OF tr_aufnr,
          lt_aufnr_detail    TYPE TABLE OF ls_aufnr_base,
          lt_client          TYPE tr_kunnr,
          lv_wa_client       TYPE LINE OF tr_kunnr,
          lt_client_info     TYPE TABLE OF ls_client_info,
          lt_equip           TYPE tr_equi,
          lv_wa_equip        TYPE LINE OF tr_equi,
          lt_equip_info      TYPE TABLE OF ls_equi_info,
          lt_equip_notes     TYPE TABLE OF ls_equi_notes,
          lt_packno          TYPE tr_packno,                " All available subpackage-numbers
          lv_wa_packno       TYPE LINE OF tr_packno,
          lt_packno_info     TYPE TABLE OF ls_packno_sinfo.

    IF lv_user_lif_parm IS NOT INITIAL.       " request is send with 'LIF' parameter in user
      CLEAR lv_wa_user_suppl.
      lv_wa_user_suppl-sign = 'I'.
      lv_wa_user_suppl-option = 'EQ'.
      lv_wa_user_suppl-low = lv_user_lif_parm-parva.
      APPEND lv_wa_user_suppl TO lt_user_suppl.
    ENDIF.

    DATA(lv_ekorg) = me->get_ekorg( ).
    APPEND VALUE #( sign = 'I' option = 'EQ' low = lv_ekorg ) TO lr_ekorg.
    DATA(lv_ekgrp) = me->get_ekgrp( ).
    APPEND VALUE #( sign = 'I' option = 'EQ' low = lv_ekgrp ) TO lr_ekgrp.

    "Get all specified filters
    TRY .
        ls_filter = it_filter_select_options[ property = 'PoNumber' ].
        lr_ponumber = VALUE #( FOR ls_options IN  ls_filter-select_options
                            ( sign = ls_options-sign
                              option = 'CP'
                              low = |*{ ls_options-low }*| )
                              ).
      CATCH cx_sy_itab_line_not_found.
    ENDTRY.
    CLEAR:ls_filter.
    TRY .
        ls_filter = it_filter_select_options[ property = 'ServiceNumber' ].
        lr_servicenumber = VALUE #( FOR ls_options IN  ls_filter-select_options
                            ( sign = ls_options-sign
                              option = 'CP'
                              low = |*{ ls_options-low }*| )
                              ).
      CATCH cx_sy_itab_line_not_found.
    ENDTRY.

    SELECT a~ebeln AS po_number, b~ebelp AS po_item, a~lifnr AS supplier,
          a~aedat AS cdate, b~menge AS amount, b~meins AS unit, c~aufnr, d~sub_packno, e~eindt AS deldate
        FROM ekko AS a
        INNER JOIN ekpo AS b ON a~ebeln = b~ebeln
        INNER JOIN ekkn AS c ON b~ebeln = c~ebeln AND b~ebelp = c~ebelp
        LEFT JOIN esll AS d ON b~packno = d~packno
        LEFT JOIN eket AS e ON b~ebeln = e~ebeln AND b~ebelp = e~ebelp
        INTO CORRESPONDING FIELDS OF TABLE @lt_po_temp UP TO 10000 ROWS
        WHERE a~lifnr IN @lt_user_suppl AND
              b~elikz NOT LIKE 'X' AND
              c~aufnr NOT LIKE '' AND
              a~ekorg IN @lr_ekorg AND
              a~ekgrp IN @lr_ekgrp AND
              a~bsart EQ 'NB' AND
              a~ebeln IN @lr_ponumber.

    LOOP AT lt_po_temp INTO lv_po_temp.
      CLEAR: lv_wa_suppl, lv_wa_aufnr, lv_wa_packno.
      lv_wa_suppl-sign = 'I'.
      lv_wa_suppl-option = 'EQ'.
      lv_wa_suppl-low = lv_po_temp-supplier.
      APPEND lv_wa_suppl TO lt_suppl.
      lv_wa_aufnr-sign = 'I'.
      lv_wa_aufnr-option = 'EQ'.
      lv_wa_aufnr-low = lv_po_temp-aufnr.
      APPEND lv_wa_aufnr TO lt_aufnr.
      lv_wa_packno-sign = 'I'.
      lv_wa_packno-option = 'EQ'.
      lv_wa_packno-low = lv_po_temp-sub_packno.
      APPEND lv_wa_packno TO lt_packno.
    ENDLOOP.

    SELECT lifnr, name1 AS name
      FROM lfa1
      INTO CORRESPONDING FIELDS OF TABLE @lt_suppl_name
      WHERE lifnr IN @lt_suppl.

    SELECT aufnr, equnr AS equ_id, kunum AS client_id
      FROM afih
      INTO CORRESPONDING FIELDS OF TABLE @lt_aufnr_detail
      WHERE aufnr IN @lt_aufnr.

    SELECT packno, srvpos AS service_number, ktext1 AS service_text
      FROM esll
      INTO CORRESPONDING FIELDS OF TABLE @lt_packno_info
      WHERE packno IN @lt_packno.

    LOOP AT lt_aufnr_detail INTO lv_aufnr_info_temp.
      CLEAR: lv_wa_client, lv_wa_equip.
      lv_wa_client-sign = 'I'.
      lv_wa_client-option = 'EQ'.
      lv_wa_client-low = lv_aufnr_info_temp-client_id.
      APPEND lv_wa_client TO lt_client.
      lv_wa_equip-sign = 'I'.
      lv_wa_equip-option = 'EQ'.
      lv_wa_equip-low = lv_aufnr_info_temp-equ_id.
      APPEND lv_wa_equip TO lt_equip.
    ENDLOOP.

    SELECT kunnr AS client_id, name1 AS name, stras AS street, pstlz AS zip, ort01 AS city, telf1 AS contact
      FROM kna1
      INTO CORRESPONDING FIELDS OF TABLE @lt_client_info
      WHERE kunnr IN @lt_client.

    SELECT DISTINCT e~equnr AS equi_id, e~sernr AS serial_number,
        a~name1 AS name, a~street AS street, a~post_code1 AS zip, a~city1 AS city, a~tel_number AS contact
      FROM equi AS e
      INNER JOIN equz AS z ON e~equnr = z~equnr
      INNER JOIN iloa AS i ON z~iloan = i~iloan
      INNER JOIN adrc AS a ON i~adrnr = a~addrnumber
      INTO CORRESPONDING FIELDS OF TABLE @lt_equip_info
      WHERE e~equnr IN @lt_equip AND z~datbi = '99991231'.

    SELECT i~objek AS equi_id, a~atwrt AS note
      FROM ausp AS a
      INNER JOIN inob AS i ON i~cuobj = a~objek
      INTO CORRESPONDING FIELDS OF TABLE @lt_equip_notes
      WHERE i~objek IN @lt_equip AND a~atinn LIKE 'GS_FLG_ZHINW'.


    LOOP AT lt_po_temp INTO lv_po_temp.
      CLEAR lv_posover_item.
      DATA: lv_suppl      TYPE ls_suppl_name,
            lv_aufnr_base TYPE ls_aufnr_base,
            lv_client     TYPE ls_client_info,
            lv_equip      TYPE ls_equi_info,
            lv_service    TYPE ls_packno_sinfo.

      lv_posover_item-po_number = lv_po_temp-po_number.
      lv_posover_item-pos = lv_po_temp-po_item.
      lv_posover_item-creation_date = lv_po_temp-cdate.
      lv_posover_item-amount = lv_po_temp-amount.
      lv_posover_item-unit = lv_po_temp-unit.
      lv_posover_item-plan_date = lv_po_temp-deldate.

      READ TABLE lt_suppl_name INTO lv_suppl WITH KEY lifnr = lv_po_temp-supplier.
      lv_posover_item-vendor_name = lv_suppl-name.
      lv_posover_item-vendor_number = lv_suppl-lifnr.

      " client info

      READ TABLE lt_aufnr_detail INTO lv_aufnr_base WITH KEY aufnr = lv_po_temp-aufnr.
      READ TABLE lt_client_info INTO lv_client WITH KEY client_id = lv_aufnr_base-client_id.
      lv_posover_item-client_full_name = lv_client-name.
      lv_posover_item-client_street = lv_client-street.
      lv_posover_item-client_city = lv_client-city.
      lv_posover_item-client_zip = lv_client-zip.
      lv_posover_item-client_contact = lv_client-contact.

      " equipment info

      READ TABLE lt_equip_info INTO lv_equip WITH KEY equi_id = lv_aufnr_base-equ_id.

      lv_posover_item-equi_full_name = lv_equip-name.
      lv_posover_item-equi_serial_number = lv_equip-serial_number.
      lv_posover_item-equi_street = lv_equip-street.
      lv_posover_item-equi_city = lv_equip-city.
      lv_posover_item-equi_zip = lv_equip-zip.
      lv_posover_item-equi_contact = lv_equip-contact.

      " service info

      READ TABLE lt_packno_info INTO lv_service WITH KEY packno = lv_po_temp-sub_packno.
      lv_posover_item-service_number = lv_service-service_number.
      lv_posover_item-service_text = lv_service-service_text.


      INSERT lv_posover_item INTO TABLE lt_posover_return.
    ENDLOOP.

    DELETE et_entityset WHERE service_number NOT IN lr_servicenumber.

    SORT lt_posover_return BY po_number ASCENDING POS ASCENDING.

    et_entityset = lt_posover_return.


  ENDMETHOD.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Protected Method Z_CL_MM_SES_ENERGY_DPC_EXT->PURCHASEORDERPOS_GET_ENTITYSET
* +-------------------------------------------------------------------------------------------------+
* | [--->] IV_ENTITY_NAME                 TYPE        STRING
* | [--->] IV_ENTITY_SET_NAME             TYPE        STRING
* | [--->] IV_SOURCE_NAME                 TYPE        STRING
* | [--->] IT_FILTER_SELECT_OPTIONS       TYPE        /IWBEP/T_MGW_SELECT_OPTION
* | [--->] IS_PAGING                      TYPE        /IWBEP/S_MGW_PAGING
* | [--->] IT_KEY_TAB                     TYPE        /IWBEP/T_MGW_NAME_VALUE_PAIR
* | [--->] IT_NAVIGATION_PATH             TYPE        /IWBEP/T_MGW_NAVIGATION_PATH
* | [--->] IT_ORDER                       TYPE        /IWBEP/T_MGW_SORTING_ORDER
* | [--->] IV_FILTER_STRING               TYPE        STRING
* | [--->] IV_SEARCH_STRING               TYPE        STRING
* | [--->] IO_TECH_REQUEST_CONTEXT        TYPE REF TO /IWBEP/IF_MGW_REQ_ENTITYSET(optional)
* | [<---] ET_ENTITYSET                   TYPE        Z_CL_MM_SES_BASE_MPC=>TT_PURCHASEORDERPOSITION
* | [<---] ES_RESPONSE_CONTEXT            TYPE        /IWBEP/IF_MGW_APPL_SRV_RUNTIME=>TY_S_MGW_RESPONSE_CONTEXT
* | [!CX!] /IWBEP/CX_MGW_BUSI_EXCEPTION
* | [!CX!] /IWBEP/CX_MGW_TECH_EXCEPTION
* +--------------------------------------------------------------------------------------</SIGNATURE>
  METHOD purchaseorderpos_get_entityset.
* Energy: get the following data for each position:
*PO number
*Item position
*Service number of the base service that belongs to the position (can be found by checking the services that are maintained for the item)
*Service text for the service number
*Amount (should usually be 1 for the base service and 0 for all other services)
*Unit
*Plan date




    DATA:
      ev_purchaseorder  TYPE  bapimepoheader-po_number,
      rt_return         TYPE TABLE OF  bapiret2,
      rt_poitem         TYPE TABLE OF  bapimepoitem,
      rt_poaddrdelivery TYPE TABLE OF bapimepoaddrdelivery,
      rt_poschedule     TYPE TABLE OF  bapimeposchedule,
      rt_services       TYPE TABLE OF bapiesllc
      .

    TRY .
*        DATA(ls_filter) = it_filter_select_options[ property = 'PoNumber' ].
*        ev_purchaseorder = ls_filter-select_options[ 1 ]-low.
*
        ev_purchaseorder = it_key_tab[ name = 'PoNumber' ]-value .


      CATCH cx_sy_itab_line_not_found.
    ENDTRY.

    CHECK ev_purchaseorder IS NOT INITIAL.

    CALL FUNCTION 'BAPI_PO_GETDETAIL1'
      EXPORTING
        purchaseorder  = ev_purchaseorder
*       ACCOUNT_ASSIGNMENT       = ' '
*       ITEM_TEXT      = ' '
*       HEADER_TEXT    = ' '
*       DELIVERY_ADDRESS         = ' '
*       VERSION        = ' '
        services       = 'X'
*       SERIALNUMBERS  = ' '
*       INVOICEPLAN    = ' '
*     IMPORTING
*       POHEADER       =
*       POEXPIMPHEADER =
      TABLES
        return         = rt_return
        poitem         = rt_poitem
        poaddrdelivery = rt_poaddrdelivery
        poschedule     = rt_poschedule
*       POACCOUNT      =
*       POCONDHEADER   =
*       POCOND         =
*       POLIMITS       =
*       POCONTRACTLIMITS         =
        poservices     = rt_services
*       POSRVACCESSVALUES        =
*       POTEXTHEADER   =
*       POTEXTITEM     =
*       POEXPIMPITEM   =
*       POCOMPONENTS   =
*       POSHIPPINGEXP  =
*       POHISTORY      =
*       POHISTORY_TOTALS         =
*       POCONFIRMATION =
*       ALLVERSIONS    =
*       POPARTNER      =
*       EXTENSIONOUT   =
*       SERIALNUMBER   =
*       INVPLANHEADER  =
*       INVPLANITEM    =
*       POHISTORY_MA   =
      .
    DATA: ls_enityset LIKE LINE OF et_entityset.


    LOOP AT rt_poitem INTO DATA(ls_poitem).
      ls_enityset-po_number =  ev_purchaseorder.
      ls_enityset-pos = ls_poitem-po_item.

      ls_enityset-amount = ls_poitem-quantity.
      ls_enityset-unit = ls_poitem-po_unit.

      TRY .
          DATA(ls_service) = rt_services[ pckg_no = ls_poitem-pckg_no  ].
          WHILE ls_service-subpckg_no IS NOT INITIAL.
            ls_service = rt_services[ pckg_no = ls_service-subpckg_no  ].
          ENDWHILE.
          ls_enityset-service_number = ls_service-service.
          ls_enityset-service_text = ls_service-short_text.
        CATCH  cx_sy_itab_line_not_found.
      ENDTRY.
      TRY.

          DATA(lv_delivery_date) = rt_poschedule[ po_item = ls_poitem-po_item ]-delivery_date.
          ls_enityset-plan_date  =   lv_delivery_date+6(4) &&  lv_delivery_date+3(2) && lv_delivery_date(2).
        CATCH cx_sy_itab_line_not_found.
      ENDTRY.
      APPEND ls_enityset TO et_entityset.



    ENDLOOP.


  ENDMETHOD.


* <SIGNATURE>---------------------------------------------------------------------------------------+
* | Instance Protected Method Z_CL_MM_SES_ENERGY_DPC_EXT->PURCHASEORDERSET_GET_ENTITY
* +-------------------------------------------------------------------------------------------------+
* | [--->] IV_ENTITY_NAME                 TYPE        STRING
* | [--->] IV_ENTITY_SET_NAME             TYPE        STRING
* | [--->] IV_SOURCE_NAME                 TYPE        STRING
* | [--->] IT_KEY_TAB                     TYPE        /IWBEP/T_MGW_NAME_VALUE_PAIR
* | [--->] IO_REQUEST_OBJECT              TYPE REF TO /IWBEP/IF_MGW_REQ_ENTITY(optional)
* | [--->] IO_TECH_REQUEST_CONTEXT        TYPE REF TO /IWBEP/IF_MGW_REQ_ENTITY(optional)
* | [--->] IT_NAVIGATION_PATH             TYPE        /IWBEP/T_MGW_NAVIGATION_PATH
* | [<---] ER_ENTITY                      TYPE        Z_CL_MM_SES_BASE_MPC=>TS_PURCHASEORDER
* | [<---] ES_RESPONSE_CONTEXT            TYPE        /IWBEP/IF_MGW_APPL_SRV_RUNTIME=>TY_S_MGW_RESPONSE_ENTITY_CNTXT
* | [!CX!] /IWBEP/CX_MGW_BUSI_EXCEPTION
* | [!CX!] /IWBEP/CX_MGW_TECH_EXCEPTION
* +--------------------------------------------------------------------------------------</SIGNATURE>
  METHOD purchaseorderset_get_entity.
    "Get the required head data for a selected purchase order - the PO number is provided in IT_KEY_TAB
    "Return the following information for the PO:
    "- The client name, address and contact data (CS order --> head data --> client address)
    "  Note: client = partner of the CS order with role AG = Sold-to-Party
    "- The equipments serial number (each CS order contains exactly one equipment), the object address and contact data of the equipment
    "  (CS order --> head data --> object address)
    "- The classification characteristic notes of the equipment (which gets returned in the property EquiNotes)
    "  This is only 1 characteristic (no need to combine multiple characteristics)

    "Connection between purchase order and CS order: At position level, see table EKKN
    "Important BAPIs:
    "- BAPI_ALM_ORDER_GET_DETAIL = Reading of Detail Data for an Order
    "- BAPI_EQUI_GETDETAIL = Read Equipment
    "- BAPI_OBJCL_GETDETAIL = Get Equipment Classification Characteristics


    DATA: lv_po_number            TYPE ebeln,                               " Purchase-Order (PO) Number from HTTP Input
          lv_po_header            TYPE bapiekkol,                           " Header of PO
          lt_po_items             TYPE TABLE OF bapiekpo,                   " PO - items
          lv_po_item              TYPE bapiekpo,                            " specific po-item
          lv_po_vendor_general    TYPE bapivendor_04,                       " general vendor data of po
          lv_order_number         TYPE aufnr,                               " order number of po-item
          lv_order_header         TYPE bapi_alm_order_header_e,             " order header
          lv_order_return         TYPE TABLE OF bapiret2,                   " return table of order header bapi
          lt_order_partner        TYPE TABLE OF bapi_alm_order_partner,     " table of partners of the order
          lv_order_partner_client TYPE bapi_alm_order_partner,              " order partner with partner role = AG
          lv_order_client_general TYPE bapivendor_04,                       " general data of order client
          lv_order_client_addr    TYPE bapicustomer_04,                     " address data of order client
          lv_equ_header           TYPE bapi_itob,                           " order equipment header
          lv_equ_addr_comp        TYPE szadr_addr1_complete,                " adress data of equipment (including communication data)
          lt_equ_tel              TYPE TABLE OF adtel,                      " telephone data table of equipment
          lv_equ_tel              TYPE adtel,                               " telephone data of equipment
          lv_equ_addr             TYPE vbadr,                               " adress data of equipment
          lt_equ_notes            TYPE TABLE OF bapi1003_alloc_values_char, " table of equipment-notes
          lv_equ_note             TYPE bapi1003_alloc_values_char.          " specific note including description = Hinweis

    " Reading input parameter

    READ TABLE it_key_tab ASSIGNING FIELD-SYMBOL(<ls_key>) WITH KEY name = 'PoNumber'.

    CHECK <ls_key> IS ASSIGNED.

    lv_po_number = <ls_key>-value.

    " Reading the order number of the purchase order

    SELECT SINGLE aufnr
      FROM ekkn
      INTO lv_order_number
      WHERE ebeln = lv_po_number AND aufnr IS NOT NULL.

    " Reading general informations eq. po-vendor, po-items, po-creat-date

    CALL FUNCTION 'BAPI_PO_GETDETAIL'
      EXPORTING
        purchaseorder = lv_po_number
      IMPORTING
        po_header     = lv_po_header
      TABLES
        po_items      = lt_po_items.

    " Reading informations about the order eq. serialnumber, order-partners

    CALL FUNCTION 'BAPI_ALM_ORDER_GET_DETAIL'
      EXPORTING
        number     = lv_order_number
      IMPORTING
        es_header  = lv_order_header
      TABLES
        et_partner = lt_order_partner
        return     = lv_order_return.

    " Getting the partner with role 'AG' of the partners table

    READ TABLE lt_order_partner INTO lv_order_partner_client WITH KEY partn_role_old = 'AG'.

    DATA lv_partner_id TYPE bapicustomer_id.
    lv_partner_id-customer = lv_order_partner_client-partner_old.

    " Reading the address-data of the order-partner with role 'AG'

    CALL FUNCTION 'BAPI_CUSTOMER_GETDETAIL2'
      EXPORTING
        customerno      = lv_partner_id-customer
      IMPORTING
        customeraddress = lv_order_client_addr.

    " Getting general vendor data from the po-vendor eq. vendor-name

    CALL FUNCTION 'BAPI_VENDOR_GETDETAIL'
      EXPORTING
        vendorno      = lv_po_header-vendor
      IMPORTING
        generaldetail = lv_po_vendor_general.

    " Getting the general equipment data eq. address number

    CALL FUNCTION 'BAPI_EQUI_GETDETAIL'
      EXPORTING
        equipment        = lv_order_header-equipment
      IMPORTING
        data_general_exp = lv_equ_header.

    " Getting the address data of the equipment-object

    CALL FUNCTION 'SD_ADDRESS_GET'
      EXPORTING
        fif_address_number = lv_equ_header-read_adrnr
      IMPORTING
        fes_address        = lv_equ_addr.                " Address

    " Getting the complete address data of the equipment-object to read the contact data

    CALL FUNCTION 'ADDR_GET_COMPLETE'
      EXPORTING
        addrnumber     = lv_equ_header-read_adrnr              " Address Number (Key of Database Table)
      IMPORTING
        addr1_complete = lv_equ_addr_comp.                " Complete Address Object (Including Communication)

    lt_equ_tel = lv_equ_addr_comp-adtel_tab.
    READ TABLE lt_equ_tel INTO lv_equ_tel INDEX 1.

    " Getting the notes of the equipment

    DATA: lt_values_num  TYPE TABLE OF bapi1003_alloc_values_num,
          lt_values_curr TYPE TABLE OF bapi1003_alloc_values_curr,
          lt_obj_return  TYPE TABLE OF bapiret2,
          lv_obj_key     TYPE bapi1003_key-object.

    lv_obj_key = lv_order_header-equipment.

    CALL FUNCTION 'BAPI_OBJCL_GETDETAIL'
      EXPORTING
        objectkey       = lv_obj_key
        objecttable     = 'EQUI'
        classnum        = 'GS_FLG_ANSTRICH'
        classtype       = '002'
        keydate         = sy-datum
        language        = 'D'
      TABLES
        allocvaluesnum  = lt_values_num
        allocvalueschar = lt_equ_notes
        allocvaluescurr = lt_values_curr
        return          = lt_obj_return.

    READ TABLE lt_equ_notes INTO lv_equ_note WITH KEY charact = 'GS_FLG_ZHINW'.

    " Assigning return variables

    er_entity-client_full_name = lv_order_client_addr-name.
    er_entity-po_number = lv_po_number.
    er_entity-client_street = lv_order_client_addr-street.
    er_entity-vendor_number = lv_po_header-vendor.
    er_entity-client_zip = lv_order_client_addr-postl_code.
    er_entity-vendor_name = lv_po_vendor_general-name.
    er_entity-client_city = lv_order_client_addr-city.
    er_entity-creation_date = lv_po_header-created_on.
    er_entity-client_contact = lv_order_client_addr-telephone.
    er_entity-equi_serial_number = lv_order_header-serialno.
    er_entity-equi_full_name = lv_equ_addr-name1.
    er_entity-equi_street = lv_equ_addr-stras.
    er_entity-equi_zip = lv_equ_addr-pstlz.
    er_entity-equi_city = lv_equ_addr-ort01.
    er_entity-equi_contact = lv_equ_tel-telnr_call.
    er_entity-equi_notes = lv_equ_note-value_char.

  ENDMETHOD.
ENDCLASS.